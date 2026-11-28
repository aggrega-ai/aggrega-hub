# required_providers pins hashicorp/azurerm so the engine installs a provider
# whose resource schema this module was written against. It is a range rather
# than an exact version because every Azure module in one root configuration
# shares one installed provider, and two exact pins that differ fail init.
# The Aggrega catalog conventions' "One Azure provider constraint for every
# Azure body" section gives an Azure body one string, which admits azurerm 5
# alone. This body takes >= 4.18, < 6 instead, the range the catalog's
# Container Apps bodies declare: it is written into the root configuration of
# the PostgreSQL flexible server it backs up, whose Azure Verified Module
# admits azurerm 4 alone, so a body admitting azurerm 5 alone could not share
# that root. Beside that module the root selects azurerm 4, and the resources
# and the lookup below take the same arguments in azurerm 4.81.0 and 5.14.0.
# This file repeats the range deliberately, because a vendored module is
# copied byte for byte and imports nothing.
terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.18, < 6"
    }
  }
}

# The server's location, read from the server itself: a backup instance takes
# the location of the server it protects. The lookup is keyed off server_id,
# a reference to the server the host's module creates, so on the apply that
# creates the server Terraform reads it once the server exists, and on every
# later plan while planning. An Azure resource ID reads
# /subscriptions/<subscription>/resourceGroups/<group>/providers/<namespace>/<type>/<name>,
# so the group is its fifth segment and the name its ninth, counting the empty
# one before the first slash.
data "azurerm_postgresql_flexible_server" "server" {
  name                = element(split("/", var.server_id), 8)
  resource_group_name = element(split("/", var.server_id), 4)
}

# The policy, as Microsoft documents a PostgreSQL flexible server's: a full
# backup into the vault store on the weekly schedule
# backup_repeating_time_intervals names, read in UTC, and the default
# retention rule deleting each backup after retention_duration. Every argument
# of the policy replaces it when it changes, and its name carries a digest of
# its schedule and retention, so a changed schedule or retention is a policy of
# another name: it is created before the one it replaces is destroyed, the
# backup instance is pointed at it in place, and the earlier policy is
# destroyed once nothing references it.
resource "azurerm_data_protection_backup_policy_postgresql_flexible_server" "backup" {
  name                            = var.policy_name
  vault_id                        = var.vault_id
  backup_repeating_time_intervals = var.backup_repeating_time_intervals
  time_zone                       = "UTC"

  default_retention_rule {
    life_cycle {
      data_store_type = "VaultStore"
      duration        = var.retention_duration
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

# The backup instance: the server, by server_id, in the server's location,
# under the policy above, in the operator's vault. It names no identity, so
# Azure Backup acts under the vault's system-assigned identity, whose roles on
# the server and its resource group are the operator's to grant.
resource "azurerm_data_protection_backup_instance_postgresql_flexible_server" "backup" {
  name             = var.instance_name
  location         = data.azurerm_postgresql_flexible_server.server.location
  vault_id         = var.vault_id
  server_id        = var.server_id
  backup_policy_id = azurerm_data_protection_backup_policy_postgresql_flexible_server.backup.id
}

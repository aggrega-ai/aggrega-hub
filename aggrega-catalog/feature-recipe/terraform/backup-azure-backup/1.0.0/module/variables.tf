# Every variable is named for the argument it sets, save retention_duration,
# the default retention rule's duration; the caller supplies each one on every
# call.

variable "server_id" {
  type        = string
  description = "Resource ID of the PostgreSQL flexible server backed up, as the module creating it publishes it."
}

variable "vault_id" {
  type        = string
  description = "Resource ID of the existing Azure Data Protection backup vault the policy and the backup instance are written into."
}

variable "policy_name" {
  type        = string
  description = "Name of the backup policy, unique in the vault."
}

variable "instance_name" {
  type        = string
  description = "Name of the backup instance, unique in the vault."
}

variable "backup_repeating_time_intervals" {
  type        = list(string)
  description = "The weekly backup's start, as one ISO 8601 repeating time interval, such as R/2024-01-07T05:00:00+00:00/P1W."
}

variable "retention_duration" {
  type        = string
  description = "How long the vault keeps each backup, as an ISO 8601 duration in days, such as P30D."
}

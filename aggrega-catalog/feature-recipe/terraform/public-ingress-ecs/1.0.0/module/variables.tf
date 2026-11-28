# listener_arn, vpc_id, priority and certificate_arn are named as the server's
# locals and infra.overrides keys they come from, host and path for the
# attachment's infra.host and values.path. The caller supplies listener_arn,
# vpc_id and host on every call, and leaves out priority, certificate_arn and
# path while each is unset.

variable "listener_arn" {
  type        = string
  description = "ARN of the operator's Application Load Balancer listener, HTTP or HTTPS, the rule is added to."
}

variable "vpc_id" {
  type        = string
  description = "ID of the VPC the service's tasks run in, where the target group is created."
}

variable "priority" {
  type        = number
  default     = null
  description = "Priority of the listener rule, from 1 to 50000 and unique on the listener; null lets the provider assign the next priority after the listener's highest."
}

variable "certificate_arn" {
  type        = string
  default     = null
  description = "ARN of a certificate covering host, added to the listener's certificates; null adds none."
}

variable "host" {
  type        = string
  description = "Host name the listener rule routes to the service, in lowercase."
}

variable "path" {
  type        = string
  default     = null
  description = "Path prefix the listener rule routes alone, such as /shop, with every path beneath it and no trailing slash; null routes every path of host."
}

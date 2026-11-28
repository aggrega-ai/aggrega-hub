# project_id and region are named as the host's infra.overrides keys they come
# from, name and service for the arguments they set, and host and path for the
# attachment's infra.host and values.path. The caller supplies each one on every
# call, save path, which it leaves out to publish every path of host.

variable "project_id" {
  type        = string
  description = "Project the Cloud Run service runs in, where every resource of the load balancer is created."
}

variable "region" {
  type        = string
  description = "Region the Cloud Run service runs in, where the serverless network endpoint group is created."
}

variable "name" {
  type        = string
  description = "Name of each resource of the load balancer, and the start of the certificate's name: lowercase letters, digits and hyphens, at most 54 characters."
}

variable "service" {
  type        = string
  description = "Name of the Cloud Run service the load balancer sends requests to."
}

variable "host" {
  type        = string
  description = "Host name the load balancer publishes the service at, and the one domain of its certificate."
}

variable "path" {
  type        = string
  default     = null
  description = "Path prefix the service is published under, such as /shop, with no trailing slash; null publishes every path of host."
}

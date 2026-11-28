# required_providers pins hashicorp/google so the engine installs a provider whose
# resource schema this module was written against. It is a range rather than an
# exact version because every Google module in one root configuration shares one
# installed provider, and two exact pins that differ fail init. The constraint
# string is the one the Aggrega catalog conventions' "One Google provider
# constraint for every Google body" section states; this file repeats it
# deliberately, because a vendored module is copied byte for byte and imports
# nothing.
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.8"
    }
  }
}

# A global external Application Load Balancer publishing one Cloud Run service at
# host, built from the resources below and nothing else: no network, address, DNS
# record, SSL policy or security policy is declared. Every resource is named name,
# save the certificate, and each lives in project.

# The serverless network endpoint group, in the service's region: the Cloud Run
# service named service as the load balancer's one backend.
resource "google_compute_region_network_endpoint_group" "this" {
  project               = var.project_id
  region                = var.region
  name                  = var.name
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = var.service
  }
}

# The backend service sending each request to the endpoint group. A serverless
# endpoint group takes no health check, so none is declared; every other setting is
# the provider's default.
resource "google_compute_backend_service" "this" {
  project               = var.project_id
  name                  = var.name
  load_balancing_scheme = "EXTERNAL_MANAGED"

  backend {
    group = google_compute_region_network_endpoint_group.this.id
  }
}

# The URL map. A request for host goes to the service: every path of it while path
# is null, and otherwise path and every path beneath it, a request for any other
# path of host being redirected to path. A request naming another host is
# redirected to host. Both redirects are temporary, 302, since a later Release may
# publish another path or host, and keep the query string.
resource "google_compute_url_map" "this" {
  project = var.project_id
  name    = var.name

  default_url_redirect {
    host_redirect          = var.host
    redirect_response_code = "FOUND"
    strip_query            = false
  }

  host_rule {
    hosts        = [var.host]
    path_matcher = "published"
  }

  path_matcher {
    name            = "published"
    default_service = var.path == null ? google_compute_backend_service.this.id : null

    dynamic "default_url_redirect" {
      for_each = var.path == null ? [] : [var.path]
      content {
        path_redirect          = default_url_redirect.value
        redirect_response_code = "FOUND"
        strip_query            = false
      }
    }

    dynamic "path_rule" {
      for_each = var.path == null ? [] : [var.path]
      content {
        paths   = [path_rule.value, "${path_rule.value}/*"]
        service = google_compute_backend_service.this.id
      }
    }
  }
}

# The certificate the load balancer presents for host, which Google issues and
# renews once host's DNS records resolve to the forwarding rule's address, and while
# they do. Changing host replaces the certificate, and the proxy cannot let go of one
# it presents before it holds the next, so the certificate is created before the one
# it replaces is destroyed, under a name carrying the first eight hexadecimal digits
# of host's SHA-256.
resource "google_compute_managed_ssl_certificate" "this" {
  project = var.project_id
  name    = "${var.name}-${substr(sha256(var.host), 0, 8)}"

  managed {
    domains = [var.host]
  }

  lifecycle {
    create_before_destroy = true
  }
}

# The proxy terminating HTTPS with the certificate and routing by the URL map.
resource "google_compute_target_https_proxy" "this" {
  project          = var.project_id
  name             = var.name
  url_map          = google_compute_url_map.this.id
  ssl_certificates = [google_compute_managed_ssl_certificate.this.id]
}

# The forwarding rule listening for HTTPS on port 443 of an ephemeral address,
# which it keeps while it exists. No rule listens on port 80.
resource "google_compute_global_forwarding_rule" "this" {
  project               = var.project_id
  name                  = var.name
  target                = google_compute_target_https_proxy.this.id
  port_range            = "443"
  ip_protocol           = "TCP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
}

output "ip_address" {
  description = "The address the load balancer listens on, which host's DNS records resolve to."
  value       = google_compute_global_forwarding_rule.this.ip_address
}

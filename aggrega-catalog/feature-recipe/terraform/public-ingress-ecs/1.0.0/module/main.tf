# required_providers pins hashicorp/aws so the engine installs a provider whose
# resource schema this module was written against. It is a range rather than an
# exact version because every AWS module in one root configuration shares one
# installed provider, and two exact pins that differ fail init. The constraint
# string is the one the Aggrega catalog conventions' "One AWS provider
# constraint for every AWS body" section states; this file repeats it
# deliberately, because a vendored module is copied byte for byte and imports
# nothing.
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.69"
    }
  }
}

# One Amazon ECS service published at host on the operator's Application Load
# Balancer, through the resources below and nothing else: no load balancer,
# listener, security group or DNS record is declared. The service registers its
# tasks with the target group, through the target_group_arn output its Recipe
# reads.

# The target group the service registers its tasks with, each task by its own
# address: target type ip, the type a task in the awsvpc network mode Fargate
# requires takes, in the VPC the tasks run in. Its name is left to the provider,
# which gives it a unique one, so a group that has to be replaced is created
# before the one it replaces is destroyed. Amazon ECS registers each task at the
# container's port, which takes the place of the group's own port; 80 is written
# because the group requires one. The health check requests / at the port each
# task is registered at, and any answer from 200 to 499 counts as healthy: it
# asks that the server answers HTTP, not that / serves a page, since the server
# declares no health check path.
resource "aws_lb_target_group" "this" {
  port        = 80
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = var.vpc_id

  health_check {
    matcher = "200-499"
  }

  lifecycle {
    create_before_destroy = true
  }
}

# The listener rule on the operator's listener, at priority where it is given and
# otherwise at the next priority after the listener's highest, which the provider
# assigns. It forwards to the target group each request whose Host header is host
# and, while path is set, whose path is path or lies beneath it; any other request
# falls to the listener's other rules and its default action, which are the
# operator's. A request reaches the service at the path it was made to.
resource "aws_lb_listener_rule" "this" {
  listener_arn = var.listener_arn
  priority     = var.priority

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }

  condition {
    host_header {
      values = [var.host]
    }
  }

  dynamic "condition" {
    for_each = var.path == null ? [] : [var.path]
    content {
      path_pattern {
        values = [condition.value, "${condition.value}/*"]
      }
    }
  }
}

# The certificate the listener presents for host, added to its certificates
# while certificate_arn is set; an HTTPS listener presents the one whose name the
# client asks for. Left unset, the listener presents the certificates it already
# holds. Destroying this resource, as removing the attachment, changing
# certificate_arn or destroying the configuration does, removes the certificate
# from the listener whoever added it, every other service the listener serves
# included, so certificate_arn names only a certificate the listener does not
# already hold and no other configuration adds. Whether it is added is decided
# when the plan is made, so its ARN must be known then, as an existing
# certificate's ARN written out is: Terraform refuses a count it cannot know.
resource "aws_lb_listener_certificate" "this" {
  count = var.certificate_arn == null ? 0 : 1

  listener_arn    = var.listener_arn
  certificate_arn = var.certificate_arn
}

output "target_group_arn" {
  description = "ARN of the target group, given once the listener rule forwards to it, since Amazon ECS creates a service with a target group only once the group is attached to a load balancer."
  value       = aws_lb_target_group.this.arn
  depends_on  = [aws_lb_listener_rule.this]
}

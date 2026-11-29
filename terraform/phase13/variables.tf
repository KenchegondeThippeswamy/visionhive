variable "region" {
  description = "AWS region for the temporary CI/CD lab host."
  type        = string
  default     = "ap-southeast-2"
}

variable "vpc_cidr" {
  description = "CIDR for the isolated, single-subnet Phase 13 lab VPC."
  type        = string
  default     = "10.13.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.vpc_cidr)) ? tonumber(split("/", var.vpc_cidr)[1]) == 16 : false
    error_message = "vpc_cidr must be a valid IPv4 /16."
  }
}

variable "instance_type" {
  description = "One 16 GiB host for Jenkins, SonarQube, Nexus and Tomcat. Stop or destroy it when the lab is idle."
  type        = string
  default     = "t3.xlarge"
}

variable "key_name" {
  description = "Dedicated EC2 key pair name registered by this stack for Ansible SSH."
  type        = string
  default     = "visionhive-phase13-ansible"
}

variable "public_key_path" {
  description = "Path to the generated SSH public key, relative to terraform/phase13."
  type        = string
  default     = "phase13-ansible.pub"
}

variable "admin_cidr" {
  description = "Your current public IPv4 CIDR (/32). Restricts SSH and the HTTP reverse proxy."
  type        = string
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) ? tonumber(split("/", var.admin_cidr)[1]) >= 24 : false
    error_message = "Set admin_cidr to your own IPv4 /24 or narrower CIDR, such as 203.0.113.10/32."
  }
}

variable "github_webhook_cidrs" {
  description = "Current GitHub hooks CIDRs from https://api.github.com/meta. Add them only if GitHub webhooks should trigger Jenkins."
  type        = list(string)
  default     = []
}

variable "root_volume_gib" {
  description = "Encrypted gp3 root volume for artifacts, SonarQube and Nexus data."
  type        = number
  default     = 100
  validation {
    condition     = var.root_volume_gib >= 80 && var.root_volume_gib <= 200
    error_message = "root_volume_gib must be between 80 and 200 GiB for this lab."
  }
}

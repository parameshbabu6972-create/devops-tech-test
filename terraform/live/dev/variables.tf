variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "project_name" {
  type        = string
  description = "Base project name"
  default     = "devops-tech-test"
}

variable "environment" {
  type        = string
  description = "Environment name (e.g., dev, prod)"
  default     = "dev"
}

variable "vpc_cidr" {
  type        = string
  default     = "10.0.0.0/16"
}

variable "ecs_instance_type" {
  type    = string
  default = "t3.small"
}

variable "ecs_desired_capacity" {
  type    = number
  default = 2
}

variable "ecs_min_size" {
  type    = number
  default = 1
}

variable "ecs_max_size" {
  type    = number
  default = 3
}

variable "service_desired_count" {
  type    = number
  default = 2
}

variable "mongodb_uri" {
  type        = string
  description = "MongoDB connection string (Atlas/DocumentDB)"
}

variable "ec2_key_name" {
  type        = string
  description = "Optional EC2 key pair name for SSH access"
  default     = null
}

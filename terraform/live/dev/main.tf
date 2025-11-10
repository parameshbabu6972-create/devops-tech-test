terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
    template = {
      source = "hashicorp/template"
    }
  }

  backend "s3" {}
}

provider "aws" {
  region = var.aws_region
}

locals {
  project = "${var.project_name}-${var.environment}"
}

data "aws_availability_zones" "available" {
  state = "available"
}

module "vpc" {
  source               = "../../modules/vpc"
  project              = local.project
  vpc_cidr             = var.vpc_cidr
  public_subnet_cidrs  = [for i, _ in tolist(slice(data.aws_availability_zones.available.names, 0, 2)) : cidrsubnet(var.vpc_cidr, 8, i)]
  private_subnet_cidrs = [for i, _ in tolist(slice(data.aws_availability_zones.available.names, 0, 2)) : cidrsubnet(var.vpc_cidr, 8, i + 10)]
  azs                  = slice(data.aws_availability_zones.available.names, 0, 2)
}

module "ecr" {
  source = "../../modules/ecr"
  name   = "${local.project}-app"
}

module "ecs_cluster" {
  source             = "../../modules/ecs-cluster"
  project            = local.project
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  instance_type      = var.ecs_instance_type
  desired_capacity   = var.ecs_desired_capacity
  min_size           = var.ecs_min_size
  max_size           = var.ecs_max_size
  key_name           = var.ec2_key_name
}

module "alb" {
  source            = "../../modules/alb"
  project           = local.project
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
}

module "ecs_service" {
  source           = "../../modules/ecs-service"
  project          = local.project
  cluster_name     = module.ecs_cluster.cluster_name
  subnet_ids       = module.vpc.private_subnet_ids
  alb_sg_id        = module.alb.alb_sg_id
  vpc_id           = module.vpc.vpc_id
  target_group_arn = module.alb.target_group_arn
  container_image  = "${module.ecr.repository_url}:latest"
  desired_count    = var.service_desired_count
  app_env          = var.environment
  mongodb_uri      = var.mongodb_uri
}

output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

output "ecs_cluster_name" {
  value = module.ecs_cluster.cluster_name
}

output "ecs_service_name" {
  value = module.ecs_service.service_name
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}

variable "project" {}
variable "private_subnet_ids" { type = list(string) }
variable "instance_type" { default = "t3.small" }
variable "desired_capacity" { default = 2 }
variable "min_size" { default = 1 }
variable "max_size" { default = 3 }
variable "key_name" { default = null }

data "aws_ssm_parameter" "ami" {
  name = "/aws/service/ecs/optimized-ami/amazon-linux-2/recommended/image_id"
}

resource "aws_iam_role" "ecs_instance_role" {
  name = "${var.project}-ecs-instance-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Action = "sts:AssumeRole",
      Principal = { Service = "ec2.amazonaws.com" },
      Effect = "Allow"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_instance" {
  role       = aws_iam_role.ecs_instance_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"
}

resource "aws_iam_role_policy_attachment" "cw_agent" {
  role       = aws_iam_role.ecs_instance_role.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_instance_profile" "ecs" {
  name = "${var.project}-ecs-instance-profile"
  role = aws_iam_role.ecs_instance_role.name
}

resource "aws_security_group" "ecs_instances" {
  name        = "${var.project}-ecs-ec2-sg"
  description = "ECS container instances"
  vpc_id      = var.vpc_id
  ingress { from_port = 0, to_port = 0, protocol = "-1", self = true }
  egress  { from_port = 0, to_port = 0, protocol = "-1", cidr_blocks = ["0.0.0.0/0"] }
}

variable "vpc_id" {}

resource "aws_ecs_cluster" "this" {
  name = "${var.project}-cluster"
}

data "template_cloudinit_config" "user_data" {
  gzip          = false
  base64_encode = true
  part {
    content_type = "text/x-shellscript"
    content      = <<-EOF
      #!/bin/bash
      echo "ECS_CLUSTER=${aws_ecs_cluster.this.name}" >> /etc/ecs/ecs.config
    EOF
  }
}

resource "aws_launch_template" "this" {
  name_prefix   = "${var.project}-ecs-"
  image_id      = data.aws_ssm_parameter.ami.value
  instance_type = var.instance_type
  iam_instance_profile { name = aws_iam_instance_profile.ecs.name }
  user_data = data.template_cloudinit_config.user_data.rendered
  key_name  = var.key_name
  vpc_security_group_ids = [aws_security_group.ecs_instances.id]
}

resource "aws_autoscaling_group" "this" {
  name                = "${var.project}-ecs-asg"
  desired_capacity    = var.desired_capacity
  min_size            = var.min_size
  max_size            = var.max_size
  vpc_zone_identifier = var.private_subnet_ids
  launch_template {
    id      = aws_launch_template.this.id
    version = "$Latest"
  }
  tag {
    key                 = "Name"
    value               = "${var.project}-ecs-instance"
    propagate_at_launch = true
  }
}

output "cluster_name" { value = aws_ecs_cluster.this.name }
output "ecs_instances_sg_id" { value = aws_security_group.ecs_instances.id }
output "asg_name" { value = aws_autoscaling_group.this.name }

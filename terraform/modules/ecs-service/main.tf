variable "project" {}
variable "cluster_name" {}
variable "subnet_ids" { type = list(string) }
variable "alb_sg_id" {}
variable "vpc_id" {}
variable "target_group_arn" {}
variable "container_image" {}
variable "desired_count" { default = 2 }
variable "app_env" { default = "dev" }
variable "mongodb_uri" {}

resource "aws_security_group" "service" {
  name   = "${var.project}-svc-sg"
  vpc_id = var.vpc_id

  ingress {
    description      = "Allow from ALB"
    from_port        = 3000
    to_port          = 3000
    protocol         = "tcp"
    security_groups  = [var.alb_sg_id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_cloudwatch_log_group" "this" {
  name              = "/ecs/${var.project}"
  retention_in_days = 7
}

resource "aws_iam_role" "task_execution" {
  name = "${var.project}-task-exec-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Action = "sts:AssumeRole",
      Principal = { Service = "ecs-tasks.amazonaws.com" },
      Effect = "Allow"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "task_exec_attach" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role" "task_role" {
  name = "${var.project}-task-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Action = "sts:AssumeRole",
      Principal = { Service = "ecs-tasks.amazonaws.com" },
      Effect = "Allow"
    }]
  })
}

resource "aws_ecs_task_definition" "this" {
  family                   = "${var.project}-task"
  network_mode             = "awsvpc"
  requires_compatibilities = ["EC2"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.task_execution.arn
  task_role_arn            = aws_iam_role.task_role.arn
  container_definitions = jsonencode([
    {
      name      : "app",
      image     : var.container_image,
      essential : true,
      portMappings : [{ containerPort: 3000, protocol: "tcp" }],
      environment: [
        { name: "APP_ENV", value: var.app_env },
        { name: "MONGODB_URI", value: var.mongodb_uri }
      ],
      logConfiguration: {
        logDriver: "awslogs",
        options: {
          "awslogs-group": aws_cloudwatch_log_group.this.name,
          "awslogs-region": data.aws_region.current.name,
          "awslogs-stream-prefix": "ecs"
        }
      }
    }
  ])
}

data "aws_region" "current" {}

resource "aws_ecs_service" "this" {
  name            = "${var.project}-service"
  cluster         = var.cluster_name
  task_definition = aws_ecs_task_definition.this.arn
  desired_count   = var.desired_count
  launch_type     = "EC2"
  network_configuration {
    subnets         = var.subnet_ids
    security_groups = [aws_security_group.service.id]
    assign_public_ip = false
  }
  load_balancer {
    target_group_arn = var.target_group_arn
    container_name   = "app"
    container_port   = 3000
  }
  lifecycle {
    ignore_changes = [desired_count] # allow manual scaling without drift
  }
}

output "service_name" { value = aws_ecs_service.this.name }
output "task_definition_arn" { value = aws_ecs_task_definition.this.arn }
output "service_sg_id" { value = aws_security_group.service.id }

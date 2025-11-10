# DevOps Tech Test – ECS (EC2) + Node.js + MongoDB

This repo contains:
- A simple Node.js app that connects to MongoDB (Atlas/DocumentDB).
- Dockerfile for containerizing the app.
- Terraform to deploy the app to **AWS ECS (EC2)** behind an **Application Load Balancer**.
- Terraform backend in S3 with state locking in DynamoDB (via `terraform/bootstrap`).

## Repo Layout
```
app/                         # Node.js app + Dockerfile
terraform/
  bootstrap/                 # One-time: create S3 bucket + DynamoDB lock table
  modules/                   # Reusable Terraform modules
    vpc/                     # VPC, public/private subnets, NAT
    ecr/                     # ECR repository
    ecs-cluster/             # ECS cluster (EC2 capacity via ASG)
    alb/                     # Internet-facing ALB + target group + listener
    ecs-service/             # Task def + Service (awsvpc) + IAM + logs + SG
  live/dev/                  # Environment composition (variables + outputs)
README.md
comparison-ecs-ec2-vs-fargate.md
```

---

## 1) Bootstrap the Terraform Backend (S3 + DynamoDB)
These resources **must exist before** you configure the `backend "s3"` in the main stack.

```bash
cd terraform/bootstrap
terraform init
terraform apply -auto-approve     -var="aws_region=us-east-1"     -var="state_bucket_name=YOUR_UNIQUE_BUCKET_NAME"     -var="lock_table_name=terraform-locks"
```

Note the outputs:
- `state_bucket`
- `lock_table`

---

## 2) Build and Push the Docker Image to ECR

The main stack creates an **ECR repository** for you. You'll push the image there.

1. Authenticate to ECR:
   ```bash
   AWS_REGION=us-east-1
   ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
   aws ecr get-login-password --region $AWS_REGION |        docker login --username AWS --password-stdin $ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com
   ```

2. Build and tag the image (tagged as `latest`):
   ```bash
   cd app
   docker build -t sample-node-mongo-ecs:latest .
   REPO_URL=$(terraform -chdir=../terraform/live/dev output -raw ecr_repository_url || echo "$ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/devops-tech-test-dev-app")
   docker tag sample-node-mongo-ecs:latest "$REPO_URL:latest"
   docker push "$REPO_URL:latest"
   ```

> **Tip:** If you haven't applied the Terraform stack yet, the repo URL will be unknown. You can either:
> - Apply Terraform first (it creates the repo and outputs the URL), then push; **or**
> - Manually create an ECR repo and replace `REPO_URL` above.

---

## 3) Deploy the Infrastructure (ECS on EC2 + ALB)

1. Configure the remote backend in `terraform/live/dev/backend.hcl`:
   ```hcl
   bucket         = "YOUR_UNIQUE_BUCKET_NAME"
   key            = "dev/terraform.tfstate"
   region         = "us-east-1"
   dynamodb_table = "terraform-locks"
   encrypt        = true
   ```

2. Set variables and apply. **Provide your MongoDB connection string** (Atlas or DocumentDB) through `-var` or a tfvars file:

   ```bash
   cd terraform/live/dev
   terraform init -backend-config=backend.hcl
   terraform plan -var="mongodb_uri=mongodb+srv://USER:PASS@CLUSTER.mongodb.net/mydb"                     -var="environment=dev"                     -var="project_name=devops-tech-test"                     -var="aws_region=us-east-1"
   terraform apply -auto-approve -var="mongodb_uri=mongodb+srv://USER:PASS@CLUSTER.mongodb.net/mydb"
   ```

3. After apply, note outputs:
   - **ALB DNS name** – public URL of the app (`/` and `/health` available).
   - **ECS cluster name**
   - **ECS service name**
   - **ECR repository URL**

---

## 4) Access the Application
- Find the `alb_dns_name` output, e.g. `http://my-alb-123456.us-east-1.elb.amazonaws.com`.
- Endpoints:
  - `/health` – returns `{ status: "ok", env: "..." }`
  - `/` – attempts a simple DB operation and returns counts
  - `POST /cats/:name` – demo write

Ensure your MongoDB firewall allows connections from your ECS task subnets or VPC (for Atlas, use VPC peering or allowlist of the NAT gateway public IP if using public access).

---

## 5) Notes
- The ECS service uses **awsvpc** network mode with **IP** target type on the ALB TG.
- ASG capacity runs in **private subnets** (with NAT) for image pulls and outbound.
- The ALB is **public** in the public subnets on port 80.
- Environment variables `MONGODB_URI` and `APP_ENV` are configured in the task definition.
- Logs go to CloudWatch Logs at `/ecs/<project>`.

---

## 6) Cleaning Up
```bash
terraform destroy
# then optionally destroy backend resources
(cd ../../bootstrap && terraform destroy)
```

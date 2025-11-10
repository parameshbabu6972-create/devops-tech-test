# Example backend file. Supply values via -backend-config=backend.hcl
bucket = "YOUR_TF_STATE_BUCKET_NAME"
key    = "dev/terraform.tfstate"
region = "us-east-1"
dynamodb_table = "terraform-locks"
encrypt = true

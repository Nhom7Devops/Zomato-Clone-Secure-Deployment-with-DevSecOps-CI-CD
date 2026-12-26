output "state_bucket_name" {
  description = "Tên S3 bucket lưu Terraform state (dán vào backend.hcl)"
  value       = aws_s3_bucket.tfstate.id
}

output "lock_table_name" {
  description = "Tên bảng DynamoDB khóa state (dán vào backend.hcl)"
  value       = aws_dynamodb_table.tflock.name
}

variable "aws_region" {
  description = "AWS region tạo S3 bucket và bảng DynamoDB lưu Terraform state"
  type        = string
  default     = "ap-southeast-1"
}

variable "project_name" {
  description = "Tiền tố đặt tên cho tài nguyên"
  type        = string
  default     = "zomato-devsecops"
}

variable "state_bucket_name" {
  description = "Tên S3 bucket (phải duy nhất toàn cầu). Để trống => tự ghép với Account ID"
  type        = string
  default     = ""
}

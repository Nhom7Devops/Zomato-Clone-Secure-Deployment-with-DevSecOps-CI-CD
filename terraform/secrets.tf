# IAM role cho EC2 Kubernetes đọc 3 tham số SSM Parameter Store (SecureString, Standard Tier).
# Giá trị nạp qua AWS CLI sau khi apply để không đưa secret vào code hoặc tfstate.
data "aws_caller_identity" "current" {}

locals {
  ssm_parameter_paths = {
    platform = "/${var.project_name}/platform"
    dev_app  = "/${var.project_name}/dev-app"
    prod_app = "/${var.project_name}/prod-app"
  }
  ssm_parameter_arns = [
    for path in values(local.ssm_parameter_paths) :
    "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter${path}"
  ]
}

data "aws_iam_policy_document" "k8s_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "k8s_eso" {
  name               = "${var.project_name}-k8s-eso-role"
  assume_role_policy = data.aws_iam_policy_document.k8s_assume_role.json
}

data "aws_iam_policy_document" "k8s_eso" {
  statement {
    sid    = "ReadZomatoSSMParameters"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
    ]
    resources = local.ssm_parameter_arns
  }

  statement {
    sid    = "DecryptZomatoSSMParameters"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
    ]
    resources = [
      "arn:aws:kms:${var.aws_region}:${data.aws_caller_identity.current.account_id}:key/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "k8s_eso" {
  name   = "${var.project_name}-k8s-eso-policy"
  role   = aws_iam_role.k8s_eso.id
  policy = data.aws_iam_policy_document.k8s_eso.json
}

resource "aws_iam_instance_profile" "k8s_eso" {
  name = "${var.project_name}-k8s-eso-profile"
  role = aws_iam_role.k8s_eso.name
}

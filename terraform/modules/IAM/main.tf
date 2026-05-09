data "aws_s3_bucket" "terraform_backend" {
  bucket = var.s3_bucket_name
}

resource "aws_iam_policy" "terraform_state_policy" {
  name        = "terraform-state-policy"
  description = "Policy for Terraform to access S3 tfstate bucket"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3TfstateAccess"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]
        Resource = "${data.aws_s3_bucket.terraform_backend.arn}/terraform.tfstate"
      },
      {
        Sid    = "S3BucketRead"
        Effect = "Allow"
        Action = [
          "s3:ListBucket",
          "s3:GetBucketVersioning"
        ]
        Resource = data.aws_s3_bucket.terraform_backend.arn
      },
      { # maybe we should add the dynamodb for the S3
        Sid    = "DynamoDBLocking"
        Effect = "Allow"
        Action = [
          "dynamodb:DescribeTable",
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:DeleteItem"
        ]
        Resource = "arn:aws:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/terraform-locks"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "terraform_policy_attachment" {
  role       = aws_iam_role.terraform_role.name
  policy_arn = aws_iam_policy.terraform_state_policy.arn
}


data "aws_caller_identity" "current" {}
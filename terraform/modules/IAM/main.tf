data "aws_s3_bucket" "s3_bucket_backend" {
  bucket = var.s3_bucket_name
}

resource "aws_iam_policy" "s3_bucket_backend_iam_policy" {
  name        = ""
  description = ""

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
      }
    ]
  })
}
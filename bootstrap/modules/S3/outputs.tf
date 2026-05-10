output "s3_bucket_name" {
  value = aws_s3_bucket.s3_bucket_backend.id
}

output "s3_bucket_arn" {
  value = aws_s3_bucket.s3_bucket_backend.arn
}

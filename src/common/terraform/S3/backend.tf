terraform {
  backend "s3" {
    bucket         = "tfbackend-bucket"
    key            = "terraform.tfstate"
    region         = "eu-west-3"
    use_lockfile   = true
    encrypt        = true
  }
}
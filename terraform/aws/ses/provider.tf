terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-west-1" # SES is commonly used in us-east-1, but can be changed
  profile = "PowerUserAccessEKSAddOn-448923944987"
}

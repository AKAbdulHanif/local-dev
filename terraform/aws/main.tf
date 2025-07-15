provider "aws" {
  region = "eu-west-2"
}

locals {
  vpc_cidr = "10.0.0.0/16" # 10.0.0.0 - 10.0.255.255
  availability_zones = [
    "euw2-az1",
    "euw2-az2",
    "euw2-az3",
  ]
}


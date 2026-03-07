variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "us-east-1"
}

variable "home_ip" {
  description = "Your home IP address allowed to connect (CIDR notation)"
  type        = string
  default     = "70.106.201.114/32"
}

variable "instance_type" {
  description = "EC2 instance type (t3.micro is low cost, ~$0.0104/hr)"
  type        = string
  default     = "t3.micro"
}

variable "ami_id" {
  description = "Amazon Linux 2023 AMI ID (update per region)"
  type        = string
  default     = "ami-0c02fb55956c7d316" # Amazon Linux 2023 us-east-1
}

variable "key_pair_name" {
  description = "Name of the existing EC2 Key Pair for SSH access"
  type        = string
}

variable "users" {
  description = "List of OS users to create on the VM"
  type        = list(string)
  default     = ["devuser1", "devuser2"]
}

variable "volume_size_gb" {
  description = "Root EBS volume size in GB"
  type        = number
  default     = 20
}

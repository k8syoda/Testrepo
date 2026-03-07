# AWS Docker VM — Terraform Setup

Low-cost EC2 instance for running Docker containers, locked down to a single home IP.

## What It Creates

| Resource | Details |
|---|---|
| EC2 instance | `t3.micro` — Amazon Linux 2023 |
| Security Group | SSH (22) + HTTPS (443) from `70.106.201.114` only |
| Elastic IP | Static public IP (survives reboots) |
| EBS volume | 20 GB gp3, encrypted |
| IAM role | SSM Session Manager access |
| OS users | `devuser1`, `devuser2` — both in `docker` group |

**Estimated cost:** ~$10/month (on-demand). Use a Spot instance to cut costs ~70%.

## Prerequisites

1. [Terraform >= 1.3](https://developer.hashicorp.com/terraform/install)
2. AWS CLI configured (`aws configure`)
3. An existing EC2 Key Pair in the target region

## Usage

```bash
# 1. Copy and fill in your values
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars — set key_pair_name at minimum

# 2. Initialize
terraform init

# 3. Preview changes
terraform plan

# 4. Apply
terraform apply
```

After apply, Terraform prints the SSH commands for each user:

```
Outputs:
ssh_commands = {
  "devuser1" = "ssh -i <your-key.pem> devuser1@<elastic-ip>"
  "devuser2" = "ssh -i <your-key.pem> devuser2@<elastic-ip>"
}
```

## Adding SSH Keys for Users

The bootstrap script creates the users but you must add their public keys:

```bash
# On the VM (as ec2-user / via SSM):
echo "ssh-rsa AAAA... user1-pubkey" >> /home/devuser1/.ssh/authorized_keys
echo "ssh-rsa AAAA... user2-pubkey" >> /home/devuser2/.ssh/authorized_keys
```

## Running a Docker Container on Port 443

```bash
# SSH into the VM as either user
ssh -i my-key.pem devuser1@<elastic-ip>

# Run a container bound to port 443
docker run -d -p 443:443 --name my-app my-image:latest
```

Access it from your home machine at `https://<elastic-ip>`.

## Security Design

- **AWS Security Group**: only `70.106.201.114/32` can reach ports 22 and 443
- **OS firewall (firewalld)**: same restriction at the OS level (defence in depth)
- **SSH**: password auth disabled; root login disabled; key-based only
- **IMDSv2**: instance metadata service requires session tokens
- **EBS**: root volume is encrypted at rest

## Destroying

```bash
terraform destroy
```

output "instance_id" {
  description = "EC2 instance ID"
  value       = aws_instance.docker_vm.id
}

output "public_ip" {
  description = "Elastic (static) public IP of the VM"
  value       = aws_eip.docker_vm_eip.public_ip
}

output "security_group_id" {
  description = "Security group ID"
  value       = aws_security_group.docker_vm_sg.id
}

output "ssh_commands" {
  description = "SSH commands for each user"
  value = {
    for u in var.users :
    u => "ssh -i <your-key.pem> ${u}@${aws_eip.docker_vm_eip.public_ip}"
  }
}

output "instance_type" {
  description = "Instance type used"
  value       = aws_instance.docker_vm.instance_type
}

output "estimated_monthly_cost" {
  description = "Rough monthly cost estimate for t3.micro in us-east-1"
  value       = "~$7.60/month (t3.micro on-demand) + ~$0.96/mo EIP + ~$1.60/mo 20GB gp3 = ~$10.16/mo total"
}

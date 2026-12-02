output "instance_id" {
  value       = aws_instance.ci.id
  description = "EC2 instance ID; use this for Session Manager and stop/start operations."
}

output "public_ip" {
  value       = aws_instance.ci.public_ip
  description = "Temporary public IPv4 address, reachable only from admin_cidr."
}

output "ssh_command" {
  value       = "ssh -i <private-key> ubuntu@${aws_instance.ci.public_ip}"
  description = "SSH command template for Ansible access."
}

output "monthly_cost_reminder" {
  value = "This lab creates a paid 4-vCPU EC2 host and encrypted EBS volume; stop or terraform destroy it after use."
}

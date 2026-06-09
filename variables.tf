# AWS region where all resources are deployed.
variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "us-east-1"
}

# Ports that must never be exposed to the public internet (0.0.0.0/0 or ::/0).
# Any inbound rule opening one of these ports to the world is revoked immediately.
# Defaults cover the most commonly exploited management and legacy service ports.
variable "blocked_ports" {
  description = "TCP/UDP ports that must not be exposed to 0.0.0.0/0. Inbound rules opening these ports to the internet are revoked immediately."
  type        = list(number)
  default     = [21, 22, 23, 3389] # FTP, SSH, Telnet, RDP
}

variable "lambda_timeout" {
  description = "Lambda function timeout in seconds. Must be long enough to complete the EC2 revoke API call."
  type        = number
  default     = 10
}

variable "lambda_memory_size" {
  description = "Lambda function memory size in MB"
  type        = number
  default     = 128
}

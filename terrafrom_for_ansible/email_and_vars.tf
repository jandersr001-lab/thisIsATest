# --- EMAIL SERVICE (AWS SES) ---
resource "aws_ses_email_identity" "notification_email" {
  email = var.alert_email_address
}

# --- INPUT VARIABLES ---
variable "vpc_id" {
  type        = string
  description = "The target AWS VPC ID"
}

variable "private_subnet_ids" {
  type        = list(string)
  description = "The target Subnet IDs allocated for cluster computation"
}

variable "alert_email_address" {
  type        = string
  description = "The destination email utilized by your tracking or notifier software stack."
  default     = "devops-alerts@yourdomain.com"
}

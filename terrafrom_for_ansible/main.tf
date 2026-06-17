provider "aws" {
  region = "us-east-1"
}

# --- ECS CLUSTER ---
resource "aws_ecs_cluster" "this" {
  name = "rhel-ecs-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

# --- IAM ROLE FOR RHEL INSTANCES ---
resource "aws_iam_role" "ecs_instance_role" {
  name = "rhel-ecs-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

# Attach standard ECS and CloudWatch policies
resource "aws_iam_role_policy_attachment" "ecs_ec2" {
  role       = aws_iam_role.ecs_instance_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"
}

resource "aws_iam_role_policy_attachment" "cw_agent" {
  role       = aws_iam_role.ecs_instance_role.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_instance_profile" "ecs_instance_profile" {
  name = "rhel-ecs-instance-profile"
  role = aws_iam_role.ecs_instance_role.name
}

# --- RED HAT MARKETPLACE AMI DATA ---
data "aws_ami" "rhel9" {
  most_recent = true
  owners      = ["309956199498"] # Official Red Hat Owner ID

  filter {
    name   = "name"
    values = ["RHEL-9.*_HVM-*-x86_64-*"]
  }
}

# --- SECURITY GROUP ---
resource "aws_security_group" "ecs_nodes" {
  name        = "ecs-node-sg"
  description = "Allow cluster communication"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- LAUNCH TEMPLATE WITH BOOTSTRAP USERDATA ---
resource "aws_launch_template" "rhel_ecs" {
  name_prefix   = "rhel-ecs-template-"
  image_id      = data.aws_ami.rhel9.id
  instance_type = "t3.medium" # Minimum recommended sizing for running both agent and monitoring tools

  iam_instance_profile {
    arn = aws_iam_instance_profile.ecs_instance_profile.arn
  }

  network_interfaces {
    associate_public_ip_address = false
    security_groups             = [aws_security_group.ecs_nodes.id]
  }

  # Render user_data from a separate shell script
  user_data = base64encode(templatefile("${path.module}/userdata.sh", {
    cluster_name = aws_ecs_cluster.this.name
  }))

  tag_specifications {
    resource_type = "instance"
    tags = { Name = "rhel-ecs-node" }
  }
}

# --- AUTO SCALING GROUP ---
resource "aws_autoscaling_group" "ecs_asg" {
  name_prefix         = "asg-rhel-ecs-"
  vpc_zone_identifier = var.private_subnet_ids
  min_size            = 1
  max_size            = 3
  desired_capacity    = 1

  launch_template {
    id      = aws_launch_template.rhel_ecs.id
    version = "$Latest"
  }

  tag {
    key                 = "AmazonECSManaged"
    value               = true
    propagate_at_launch = true
  }
}

# --- ECS CAPACITY PROVIDER ---
resource "aws_ecs_capacity_provider" "this" {
  name = "rhel-asg-capacity-provider"

  auto_scaling_group_provider {
    auto_scaling_group_arn         = aws_autoscaling_group.ecs_asg.arn
    managed_termination_protection = "DISABLED"

    managed_scaling {
      maximum_scaling_step_size = 2
      minimum_scaling_step_size = 1
      status                    = "ENABLED"
      target_capacity           = 80
    }
  }
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  cluster_name       = aws_ecs_cluster.this.name
  capacity_providers = [aws_ecs_capacity_provider.this.name]

  default_capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.this.name
    weight            = 100
  }
}

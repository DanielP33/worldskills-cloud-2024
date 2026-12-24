# Auto Scaling Group — web-vpc (us-east-1)

## Overview

Hosts `www.nacional.pt` — shared public web tier used by both ENTA and EPPV.

## VPC / Subnet
- VPC: `web-vpc` (10.0.16.0/20)
- Subnets: All 3 public subnets across 3 Availability Zones
- Internet-facing NLB spans all 3 AZs

## Launch Template

| Setting | Value |
|---------|-------|
| Instance type | M5.large |
| AMI | Amazon Linux 2023 (Quick Start reference; the separate setup guide describes an Ubuntu-based AMI) |
| Volume | 30 GiB |
| Detailed monitoring | Enabled (1-minute CloudWatch metrics) |
| Key pair | us-east-1 key pair |

### User Data (Amazon Linux reference bootstrap)

The repository contains both a reference Amazon Linux bootstrap and an Ubuntu-based manual setup. The notes do not independently establish which AMI was used in the original event; choose one reproducible path and validate it for a new build.

```bash
#!/bin/bash
# Mount EFS
yum install -y amazon-efs-utils
mkdir -p /var/www/html
mount -t efs -o tls,ro fs-XXXXXXXX:/ /var/www/html

# Install Apache + PHP
yum install -y httpd php
systemctl enable httpd
systemctl start httpd

# Install stress-ng (required for ASG evaluation)
yum install -y stress-ng

# HTTPS redirect — configure HTTP -> HTTPS in the web tier, not the NLB listener
```

## EFS Configuration
- Filesystem mounted read-only (`ro`) on all ASG instances
- Web root: `/var/www/html`
- Content updated once on EFS, propagates to all instances instantly

## Auto Scaling Configuration

| Setting | Value |
|---------|-------|
| Minimum capacity | 1 |
| Desired capacity | 1 |
| Maximum capacity | 3 |
| Warm-up | 60 seconds |
| Cooldown | 60 seconds |
| Instance refresh | 60 seconds |

## Step Scaling Policy

### Scale-Out
| Condition | Action |
|-----------|--------|
| CPUUtilization < 50% | 1 instance |
| 50% ≤ CPUUtilization < 75% | 2 instances |
| CPUUtilization ≥ 75% | 3 instances |

### Scale-In (same thresholds, reverse logic)
| Condition | Action |
|-----------|--------|
| 50% ≤ CPUUtilization < 75% | Desired capacity 2 |
| CPUUtilization < 50% | Desired capacity 1 |

The original intended bands represent desired capacity, not relative step-adjustment API intervals. `NewestInstance` is a termination-policy preference, subject to Availability Zone balancing and eligibility. See [setup notes](auto-scaling-group-setup.md#step-9--create-step-scaling-policies).

## Network Load Balancer

- Scheme: Internet-facing
- Reproduction recommendation: TCP port 80 and TCP port 443 forwarding to distinct target groups; configure redirect and HTTPS on the backend. See [load-balancer setup](auto-scaling-group-setup.md#step-7--configure-the-load-balancer).
- Target group: ASG instances
- DNS: `www.nacional.pt` (Route 53 CNAME → NLB DNS name)

## Testing ASG Scaling

```bash
# SSH into a running ASG instance
# Run stress-ng to simulate load
./scripts/stress-test.sh 70   # ~70% CPU load -> should trigger 2 instances
./scripts/stress-test.sh 80   # ~80% CPU load -> should trigger 3 instances
```

Monitor in CloudWatch → EC2 → CPUUtilization for the ASG.
Expect scale-out within ~2 minutes (1-minute metric + 60s warm-up).

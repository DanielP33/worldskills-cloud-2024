# Reproduction notes — scope, costs, validation and teardown

This repository is a record of the WorldSkills Portugal 2024 cloud computing competition lab. The configuration guides reflect the contest scenario and time constraints. They are not an automated provisioning system, a live endpoint, a guarantee of modern AWS console compatibility, or a production security baseline.

## Before provisioning anything

- Use an authorised disposable AWS sandbox, not an existing personal or production network. Confirm permissions and service quotas in both `us-east-1` and `us-west-2`; the lab's `LabInstanceProfile` will not exist in every AWS account.
- Plan IP ranges and an isolated DNS namespace. The original hostnames, key labels, bucket names and venue IP placeholders are scenario-specific; don't reuse real third-party domain names as public DNS.
- Review the [creation guide](creation-guide.md), [architecture decisions](architecture-decisions.md), and [execution order](execution-order.md). Confirm current images, package versions, networking and load-balancer settings before deploying.
- Estimate spend in the [AWS Pricing Calculator](https://docs.aws.amazon.com/pricing-calculator/latest/userguide/getting-started.html); set a budget and billing alerts before starting. Use unique tags to identify new lab-owned resources, including a planned teardown date.
- Use generated credentials and a secure store. The contest's key-upload requirement, public RDS endpoint, broad private-range trust, unencrypted FTP and publicly reachable administration gateways were evaluation-specific. For a production adaptation, use least-privilege roles and subnet rules, private database access, protected certificate/key lifecycle, secure file transfer, and a controlled administrative access path.

## Main cost drivers (not a price quote)

| Resource | Include in the estimate |
|---|---|
| EC2 Auto Scaling and standalone instances | Run hours, instance type, Windows licensing where applicable, EBS volumes and snapshots |
| Network Load Balancers | Running hours and capacity usage for each load balancer |
| RDS and EFS | Instance hours, database/file storage, backup retention and throughput where applicable |
| S3, SNS, Route 53 and CloudWatch | Object storage and operations, notifications, hosted zones/queries and detailed monitoring |
| Network traffic and public IPv4 | Inter-region data transfer and allocated public IPv4 addresses |

Current rates, account credits and Free Tier eligibility vary. Even small or idle resources can incur charges; do not assume the multi-region lab is free.

## Validate a new lab

1. Inspect route tables and security groups in both regions. Confirm the explicitly scoped peering prefixes and test required application traffic as well as positive and negative ICMP cases.
2. Follow the [execution checklist](execution-order.md) for S3 upload notifications, Northwind database access, DNS, service reachability and web-root synchronisation.
3. Test the HTTPS hostname and redirect as an actual client would. The original NLB setup notes mix network and application listener concepts; the [reproduction guidance](auto-scaling-group-setup.md#step-7--configure-the-load-balancer) distinguishes them.
4. Use [route-check.sh](../scripts/route-check.sh) from the intended sandbox host; compare the output to the actual assigned IPs. The helper reports non-zero exit status for a mismatch or ping execution error, while no Internet expectation is assumed by default. Use `--expect-internet` or `--expect-no-internet` only after confirming the intended host routing policy. The original lab's NAT expectation is conditional on the actual routing and required isolation.
5. Run [stress-test.sh](../scripts/stress-test.sh) only on an isolated lab instance with capacity and spend limits. The helper is deliberately load-generating and runs until stopped; monitor scaling and stop it manually after the test. Verify with actual CloudWatch metrics and ASG activities rather than assuming a requested CPU load guarantees a scale-out result.
6. Record outcomes, timestamps, resource names and any deviations; do not publish secrets or account-specific access details.

### Offline regression tests

From the repository root, run `python3 -m unittest discover -s tests -v`. The suite checks Bash syntax, route-check pass/fail/error handling and argument handling, and CPU load helper validation/exit propagation using mock commands. It never sends real pings, runs stress-ng, accesses AWS or validates the historical deployment.

The reported championship result and documented evaluation are historical. The repository's checklists and scripts are reproduction aids, not a captured set of current test results.

## Tear down after the lab

Only remove resources you created specifically for this disposable exercise. Confirm tags, account, region and data retention before each destructive step. Record any intentionally retained resources (including snapshots), and stop if a resource is shared or its ownership is unclear.

- Stop load tests and review billing first. Disable or delete lab scaling groups so instances will not be recreated; remove associated load balancers, target groups and launch templates. Terminate lab-owned standalone instances.
- Remove lab RDS instances after deciding on final snapshots/backups, and delete lab EFS mount targets/filesystems; review retained EBS volumes, AMIs, snapshot copies and database backups.
- After confirming the data can be removed, empty and delete lab S3 buckets (including versions if enabled); remove SNS subscriptions/topics, dedicated DNS records and hosted zones, CloudWatch alarms/log groups and imported certificates that are no longer needed.
- Release only lab-owned public IPv4 allocations. Remove lab peering connections, route tables, gateway endpoints, security groups, subnets and VPCs after dependent network interfaces and services are gone. Review any lab-only IAM resources separately.
- Check **both regions**, plus global services and the billing console, for missed resources. Deleted workloads do not automatically remove every backup, log or allocation.

No live deployments, cost estimates or teardown operations were performed to produce these notes.

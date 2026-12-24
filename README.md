# AWS Multi-Region Cloud Infrastructure

![WorldSkills Portugal 2024, National Champion in Cloud Computing. Built during a 21-hour competition across two AWS regions and three VPCs. Gold medal and stylised cloud-network motif.](assets/worldskills-hero.svg)

> **National Champion · WorldSkills Portugal 2024 · Skill 53 — Cloud Computing**
>
> **1st place (Regional Gold + National Gold).** In 21 hours across three competition days, I designed and deployed an AWS infrastructure connecting two simulated school sites with isolated private networks, a load-balanced shared web tier, database access and automated scaling.

| Competition scope | Documented design scope |
|---|---|
| **21 hours · 3 days** | Hands-on implementation under competition conditions |
| **2 AWS regions · 3 VPCs** | Ponta Delgada (us-east-1), Angra (us-west-2) and a shared web VPC |
| **Windows + Linux** | Networking, routing, service configuration and troubleshooting |
| **EC2 · NLB · EFS · RDS** | Elastic web tier, shared filesystem and database access |
| **S3 · SNS · Route 53 · CA** | Notifications, internal DNS, file synchronisation and service certificates |

**Explore the case study:** [Network topology](#architecture) · [Design decisions](docs/architecture-decisions.md) · [Competition context](docs/competition-context.md) · [Reproduction and teardown](docs/reproduction-notes.md)

---

## Overview

This project simulates a real-world scenario where two professional schools — **ENTA** (Ponta Delgada, Azores) and **EPPV** (Angra do Heroísmo, Azores) — migrate their IT resources to AWS. The goal: demonstrate viability by implementing a scaled-down but fully functional cloud infrastructure, including public-facing web services, private internal networks, cross-region connectivity, and a shared database tier.

The architecture was designed, configured, and evaluated under competition conditions with no pre-built templates. This repository documents the original hands-on implementation and its setup steps; it is not an infrastructure-as-code deployment or a claim that the lab is still online. Competition requirements and production recommendations are distinguished in the [reproduction notes](docs/reproduction-notes.md).

---

## Architecture

![Network diagram showing Ponta Delgada and Angra site VPCs linked by scoped cross-region peering; a third VPC hosts the shared auto-scaling web tier. The tables below describe host roles and the isolation boundary.](diagrams/rework.jpg)

### Three VPCs across two AWS regions

| VPC | Region | CIDR | Purpose |
|-----|--------|------|---------|
| `pdl-vpc` | us-east-1 | 10.0.0.0/20 | ENTA — Ponta Delgada site |
| `web-vpc` | us-east-1 | 10.0.16.0/20 | Shared public web tier |
| `angra-vpc` | us-west-2 | 172.16.0.0/16 | EPPV — Angra do Heroísmo site |

Cross-region connectivity between `pdl-vpc` and `angra-vpc` is established via **VPC Peering Connection**, restricted exclusively to `PRIVATE-NET-1` on each side — no default routes permitted on those routing tables.

---

## Key Components

### 🌐 Auto Scaling Web Tier (`web-vpc`)
- EC2 Auto Scaling Group with **step scaling policy** based on CPU utilization
- Intended capacity bands: 1 instance (CPU < 50%) → 2 instances (50% ≤ CPU < 75%) → 3 instances (CPU ≥ 75%)
- Scale-in follows the same capacity bands in reverse; the `NewestInstance` termination policy is configured, subject to ASG balancing and eligibility rules
- Web root served from **EFS** (read-only mount on each instance) — shared filesystem across all ASG nodes
- Fronted by a **Network Load Balancer**; the intended service behavior is to redirect HTTP clients to HTTPS (see the [load-balancer reproduction note](docs/auto-scaling-group-setup.md#step-7--configure-the-load-balancer))
- Detailed CloudWatch monitoring enabled (1-minute granularity)
- Historical lab hostname: `www.nacional.pt` (not asserted as a current public endpoint)

### 🔗 Cross-Region Connectivity
- VPC Peering between `pdl-vpc` (us-east-1) and `angra-vpc` (us-west-2)
- Routing restricted to PRIVATE-NET-1 ↔ PRIVATE-NET-1 only
- **No default routes** on either private routing table — intentional design to enforce network isolation

### 🗄️ RDS — MySQL (`us-east-1`)
- Single RDS MySQL instance (`northwind` identifier)
- Northwind sample database loaded and validated
- Accessible from both `cli.pdl.local` and `cli.angra.local` via MySQL Workbench

### ⚖️ Load Balancers (`pdl-vpc`)
- **Public NLB** — intended for external traffic and `cli.angra.local` → `www.enta.pt`; the [setup guide](docs/load-balancer-setup.md) records gateway targets on `srv.pdl.local`, so backend forwarding still needs verification in a rebuilt lab
- **Private NLB** — routes `cli.pdl.local` to same backend → `www.enta.pt`
- **Private NLB** (`angra-vpc`) — routes both clients to `intrawin.angra.local` + `intralux.angra.local` → `intranet.angra.local`

### 🔒 Certificate Authority
- Internal CA installed on `srv.pdl.local`
- Certificates issued for all internal services
- The original checklist records valid certificates for the intended HTTPS endpoints (except `https://intranet.angra.local/info.php` — cross-region constraint)

### 📦 S3
- Bucket created in `us-east-1` with randomised name
- Event notification triggers email on every upload via SNS
- The competition required private key pairs to be stored and labelled for judge access. This was an evaluation-specific requirement, not a recommended key-management pattern.

### 🖥️ FTP Servers
- FTP (plain and TLS) configured on `dmzwin.pdl.local` (IIS) and `dmzlux.pdl.local` (vsftpd)
- FTP (plain and TLS) configured on `intrawin.angra.local` (IIS) and `intralux.angra.local` (vsftpd)

### 🔄 File Sync
- Web roots of `dmzwin.pdl.local` ↔ `dmzlux.pdl.local` synchronised via S3 (competition target: maximum 5-minute lag)
- Web roots of `intrawin.angra.local` ↔ `intralux.angra.local` synchronised via S3 (competition target: maximum 5-minute lag)

---

## Infrastructure Map

### `pdl-vpc` — us-east-1 (10.0.0.0/20)

| Host | Subnet | Type | OS | Role |
|------|--------|------|----|------|
| `srv.pdl.local` | PUBLIC-1 (10.0.0.x) | t3.small | Ubuntu | NAT, CA, SSH/RDP gateway |
| `cli.pdl.local` | PRIVATE-1 (10.0.8.x) | m5.large | Ubuntu | Client workstation |
| `dmzwin.pdl.local` | PRIVATE-2 (10.0.9.x) | m5.large | Windows Server 2022 | IIS web + FTP |
| `dmzlux.pdl.local` | PRIVATE-2 (10.0.9.x) | t3.small | Ubuntu | Apache web + vsftpd |

### `angra-vpc` — us-west-2 (172.16.0.0/16)

| Host | Subnet | Type | OS | Role |
|------|--------|------|----|------|
| `srv.angra.local` | PUBLIC (172.16.0.x) | t3.small | Amazon Linux 2023 | NAT, Nginx web, SSH/RDP gateway |
| `cli.angra.local` | PRIVATE-2 (172.16.144.x) | m5.large | Windows Server 2022 | Client workstation |
| `intrawin.angra.local` | PRIVATE-1 (172.16.128.x) | m5.large | Windows Server 2022 | IIS intranet + FTP |
| `intralux.angra.local` | PRIVATE-1 (172.16.128.x) | t3.small | Amazon Linux 2023 | Nginx intranet + vsftpd |

---

## Network Isolation Design

A key architectural decision was enforcing strict network isolation while still enabling specific cross-region communication.

**The constraint:** `PRIVATE-NET-1` on both VPCs must have **no default route**. This means:
- The VPC subnet route tables have no default Internet route; any separate host-level egress path needs to be examined against the competition isolation requirement
- Cross-region traffic is limited to the explicitly configured peering prefixes; same-VPC traffic uses local routes
- Any misconfiguration (adding a default route) would invalidate all cross-region scoring criteria

**Expected connectivity matrix (from the original `cli.pdl.local` lab):**

| Target | Expected | Reason |
|--------|----------|--------|
| 10.0.0.100 | ✅ Reachable | srv.pdl.local — same VPC |
| 10.0.8.100 | ✅ Reachable | srv.pdl.local private interface — same VPC |
| 10.0.8.101 | ✅ Reachable | cli.pdl.local — local address |
| 10.0.9.100–102 | ✅ Reachable | srv.pdl.local private interface and DMZ servers — same VPC |
| 172.16.128.101–102 | ✅ Reachable | intrawin/intralux — via peering (PRIVATE-1 ↔ PRIVATE-1) |
| 172.16.0.100 | ❌ Not reachable | srv.angra.local — PUBLIC subnet, not in peering scope |
| 172.16.144.100–101 | ❌ Not reachable | srv.angra.local secondary interface and cli.angra.local — PRIVATE-2, not in peering scope |
| 8.8.8.8 | ⚠️ Conditional | Original check expects NAT access; verify the actual instance route and required isolation before expecting a pass |

IP labels follow the [creation guide](docs/creation-guide.md). The [route-check script](scripts/route-check.sh) tests the documented addresses and skips the Internet check unless an explicit expectation is selected. It returns non-zero on mismatches or ping errors. A blocked ping alone does not establish that all traffic is denied. The matrix lists expected outcomes, not fresh test results.

---

## DNS

Route 53 private hosted zones configured for all internal name resolution. No `/etc/hosts` entries used anywhere.

- Type **A records** for all EC2 instances and servers
- Type **CNAME records** for all Load Balancers

---

## Ports & Remote Access

| Service | Port | Entry Point | Target Machine |
|---------|------|-------------|----------------|
| SSH | 22 | srv.pdl.local (public IP) | srv.pdl.local directly |
| SSH | 222 | srv.pdl.local (public IP) | cli.pdl.local (port-forwarded) |
| SSH | 2222 | srv.pdl.local (public IP) | dmzlux.pdl.local (port-forwarded) |
| RDP | 3389 | srv.pdl.local (public IP) | cli.pdl.local (port-forwarded) |
| RDP | 3390 | srv.pdl.local (public IP) | dmzwin.pdl.local (port-forwarded) |
| SSH | 22 | srv.angra.local (public IP) | srv.angra.local directly |
| RDP | 3389 | srv.angra.local (public IP) | cli.angra.local (port-forwarded) |
| RDP | 3390 | srv.angra.local (public IP) | intrawin.angra.local (port-forwarded) |

The competition restricted ingress to its public IP and trusted private ranges. The setup guides also include broad RFC1918 rules and host-specific firewall controls; a production design should use narrower workload-specific rules rather than trust entire private address ranges.

---

## Competition Context

This infrastructure was built as part of the **WorldSkills Portugal 2024 National Championship**, Skill 53 — Cloud Computing.

- **Result:** 🥇 1st place — National Champion (Regional Gold + National Gold)
- **Duration:** 21 hours over 3 competition days (November 13–15, 2024)
- **Evaluated on:** Functionality only — no partial credit for configuration that doesn't produce working results
- **Mid-competition evaluation:** Auto Scaling Group, S3 notifications, and RDS access evaluated live at end of Day 1

The competition is run by **IEFP** (Instituto do Emprego e Formação Profissional) under WorldSkills International Skill 53. The [official national results, page 21](https://worldskillsportugal.iefp.pt/wp-content/uploads/2024/11/2024.11.22_Resultados-finais-Norte-2024.pdf#page=21) list Cloud Computing among the 2024 demonstration professions, with ENTA ranked first and awarded gold. The [municipal recognition, page 68](https://www.cm-pontadelgada.pt/cmpontadelgada/uploads/document/file/6080/ata_da_reuniao_de_camara_no_22_de_27_11_2024.pdf#page=68) identifies the winner, and the [published regional results](https://www.radiopico.com/noticia/read/17837/23) also record first place in AzoresSkills Cloud Computing.

### Validation evidence

The competition result and described live Day 1 evaluation are the historical evidence. The repository includes an [evaluation checklist](docs/execution-order.md), [connectivity test helper](scripts/route-check.sh), and [CPU load helper](scripts/stress-test.sh). These document what was tested or expected during the lab; they are not exported judge score sheets, captured test logs, or proof of a currently running deployment. The [offline regression tests](tests/test_helpers.py) exercise the local helper scripts with mock commands only; they do not prove cloud reachability or scaling. See [reproduction notes](docs/reproduction-notes.md) for a safe way to verify a new lab.

---

## Documentation

| File | Description |
|------|-------------|
| [`docs/architecture-decisions.md`](docs/architecture-decisions.md) | Why each design choice was made |
| [`docs/competition-context.md`](docs/competition-context.md) | About WorldSkills and competition rules |
| [`docs/execution-order.md`](docs/execution-order.md) | Competition day task sequence and dependencies |
| [`docs/creation-guide.md`](docs/creation-guide.md) | VPCs, instances, routing, security groups |
| [`docs/reproduction-notes.md`](docs/reproduction-notes.md) | Lab limitations, prerequisites, costs, validation and teardown |
| [`docs/auto-scaling-group-setup.md`](docs/auto-scaling-group-setup.md) | ASG base AMI build and step scaling configuration |
| [`docs/load-balancer-setup.md`](docs/load-balancer-setup.md) | NLB target groups and listeners |
| [`docs/route53-setup.md`](docs/route53-setup.md) | Private hosted zones and DNS records |
| [`docs/rds-setup.md`](docs/rds-setup.md) | RDS MySQL instance and Northwind database |
| [`docs/website-sync-setup.md`](docs/website-sync-setup.md) | S3-based web root sync between paired servers |
| [`configs/`](configs/) | Actual server configuration files |

---

## Skills Demonstrated

`AWS VPC` `EC2 Auto Scaling` `Network Load Balancer` `EFS` `RDS MySQL` `S3 Event Notifications` `Route 53` `VPC Peering` `NAT` `Certificate Authority` `IIS` `Apache` `Nginx` `vsftpd` `CloudWatch` `IAM` `Windows Server 2022` `Ubuntu` `Amazon Linux 2023`


Transit Gateway was considered as an alternative to VPC peering; it is not shown as a deployed component in the documented design.

# Home Lab

A small Windows domain built on one 8 GB laptop, plus a Cisco Packet Tracer model of the network around it.

It covers the everyday tasks of an entry-level IT role: installing Windows Server, running Active Directory, DNS and DHCP, joining a PC to the domain, managing users and groups, and applying Group Policy.

**Result:** the staff user `jdoe` signs in to `PC01` with a domain account, and Control Panel is blocked by a policy that comes from the server. [See the proof](#6-group-policy).

## Animated tour

[![Animated tour of the Home Lab](docs/images/tour-preview.png)](https://iamsantanu21.github.io/home-lab/)

**[Open the animated tour](https://iamsantanu21.github.io/home-lab/)** to watch the lab being built step by step. The drawing shows what each machine does, and the real screenshot and an explanation appear beside it. You can also download the project and open [`docs/index.html`](docs/index.html) in a browser.

The layout was inspired by [Protocol Explorer](https://protocol-explorer-alpha.vercel.app/) by Dilum Sanjaya. The code and drawings here were made for this lab.

**Want to build it yourself?** Follow the [step-by-step guide with pictures](docs/step-by-step-guide.md).

## How it was built

The Hyper-V lab was built with the PowerShell scripts in [`scripts/`](scripts), not by clicking through wizards. The scripts were written and run with the help of an AI coding assistant (Claude Code). The Packet Tracer network was built in its normal interface.

The lab follows the "Entry Level IT Labs" guide by @kencanhustle, with the differences listed [below](#differences-from-the-guide). Raw command output is in [`docs/evidence/`](docs/evidence), and everything that went wrong is in [`docs/troubleshooting.md`](docs/troubleshooting.md).

## Design

```mermaid
flowchart LR
    subgraph host["Laptop: Windows 10 Pro, Hyper-V"]
        SW["AD-Lab<br/>private virtual switch"]
        DC["DC01<br/>Windows Server 2022<br/>192.168.10.10<br/>AD DS, DNS, DHCP"]
        PC["PC01<br/>Windows 10 Enterprise<br/>DHCP: 192.168.10.100"]
        DC --- SW --- PC
    end
```

| Setting | Value |
|---|---|
| Domain | `lab.local` (NetBIOS name `LAB`) |
| Network | `192.168.10.0/24` |
| DHCP range | `192.168.10.100` to `192.168.10.200` |
| DNS server | `192.168.10.10` |
| OUs | `LAB-Users`, `LAB-Computers`, `LAB-Admins` |
| Users and groups | `jdoe` in `GG-Staff`, `asmith` in `GG-IT-Admins` |
| Group Policy | `LAB - Block Control Panel`, linked to `LAB-Users` |

The switch is private, so the lab's DHCP server can never answer devices on the home network. The VMs have no internet access for the same reason.

## Part 1: Windows domain

### 1. Domain controller

`DC01` runs Windows Server 2022 with the AD DS, DNS and DHCP roles.

![Server Manager on DC01](docs/images/ad-02-server-manager.png)

### 2. DNS

Both Active Directory zones exist, and each machine has a host record. `PC01` registered its own.

![DNS Manager showing the lab.local zone](docs/images/ad-04-dns-manager.png)

### 3. DHCP

The server is authorized in Active Directory, and `PC01` holds a lease from it.

![DHCP console showing the PC01 lease](docs/images/ad-05-dhcp-console.png)

### 4. Joining PC01 to the domain

`PC01` started with a static address for the connection tests and the join, then switched to DHCP. This is `jdoe` signed in, with `DC01` as the logon server:

![PC01 domain check as jdoe](docs/images/ad-07-pc01-domain-joined.png)

The "DNS request timed out" and "UnKnown" lines appear because the lab has no reverse lookup zone for `192.168.10.0/24`. The name lookup itself succeeds.

### 5. Users, groups and OUs

![Active Directory Users and Computers](docs/images/ad-03-users-and-computers.png)

### 6. Group Policy

The policy turns on "Prohibit access to Control Panel and PC settings" for everyone in `LAB-Users`.

![Group Policy Management](docs/images/ad-06-group-policy.png)

**The policy working:** when `jdoe` tries to open Control Panel on `PC01`, Windows refuses. This message is the expected result, not a fault.

![Control Panel blocked for jdoe on PC01](docs/images/ad-08-control-panel-blocked.png)

## Part 2: Packet Tracer network

The same idea with servers and clients in separate VLANs. Open [`ad-lab-network.pkt`](packet-tracer/ad-lab-network.pkt) in Packet Tracer 8.2.2. The commands are in [`packet-tracer/configs/`](packet-tracer/configs).

![Packet Tracer topology](docs/images/pt-01-topology.png)

| VLAN | Name | Network | Ports on SW1 |
|---|---|---|---|
| 10 | SERVERS | `192.168.10.0/24` | Fa0/1 |
| 20 | CLIENTS | `192.168.20.0/24` | Fa0/11, Fa0/12 |

`R1` routes between the VLANs over one trunk link (router on a stick). Its `ip helper-address` passes DHCP requests from the clients to `DC01`.

| Check | Screenshot |
|---|---|
| DHCP pool on DC01 | [View](docs/images/pt-02-dhcp-pool.png) |
| DNS records on DC01 | [View](docs/images/pt-03-dns-records.png) |
| VLANs and trunk on SW1 | [View](docs/images/pt-04-switch-vlans-trunk.png) |
| Router subinterfaces up | [View](docs/images/pt-05-router-interfaces.png) |
| PC01 gets an address and can ping | [View](docs/images/pt-06-pc01-dhcp-ping.png) |
| DNS lookup and route to DC01 | [View](docs/images/pt-07-pc01-dns-tracert.png) |

## Test results

| Test | Result | Evidence |
|---|---|---|
| `lab.local` and `_msdcs.lab.local` DNS zones | Present | [03](docs/evidence/03-domain-controller.txt) |
| DHCP scope and options | Active | [04](docs/evidence/04-dhcp.txt) |
| `dcdiag` on DC01 | All but one test passed, see below | [04b](docs/evidence/04b-dc-health.txt) |
| Domain join and secure channel | Healthy | [05](docs/evidence/05-client-join.txt) |
| OUs, users, groups and policy link | Created | [06](docs/evidence/06-ad-objects.txt) |
| Policy applied to `jdoe` | `NoControlPanel = 1`, Control Panel blocked | [07](docs/evidence/07-policy-test.txt) |

`dcdiag` reported one failure, `DFSREvent`. That test fails on any DFS Replication warning from the last 24 hours. The log held one warning from the server's first start, and the service logged a successful retry five minutes later. SYSVOL replication state was normal (4).

## Run it yourself

You need Windows 10 or 11 Pro with Hyper-V, membership of the `Hyper-V Administrators` group, about 60 GB of free disk space, and the Windows Server 2022 and Windows 10 Enterprise evaluation ISOs from the Microsoft Evaluation Center. With 8 GB of RAM, close other programs first.

To build it by hand, use the [step-by-step guide](docs/step-by-step-guide.md). To use the scripts:

1. Edit the paths at the top of [`LabCommon.ps1`](scripts/LabCommon.ps1).
2. Run the scripts from `scripts/` in this order:

| Script | What it does |
|---|---|
| `01-New-LabSecrets.ps1` | Generates random passwords in a file outside the repo |
| `02-New-LabVM.ps1 -Role Server` | Creates `DC01` and installs Windows Server |
| `03-Install-DomainController.ps1` | Sets the static IP, creates the domain and checks its DNS zones |
| `04-Install-Dhcp.ps1` | Installs and authorizes DHCP |
| `02-New-LabVM.ps1 -Role Client` | Creates `PC01` and installs Windows 10 |
| `05-Join-Client.ps1` | Tests the network, joins the domain, switches to DHCP |
| `06-New-ADObjects.ps1` | Creates the OUs, users, groups and policy |
| `07-Test-GroupPolicy.ps1` | Signs in once as `jdoe` and tests the policy |

Let each Windows install reach the desktop before running the next script. On an 8 GB PC, shut `DC01` down while Windows 10 installs, lower both VMs to 1.5 GB of startup memory, and start `DC01` again before step 05.

After both installs, eject and delete each VM's `answer.iso`. It holds that machine's administrator password in plain text.

The scripts were corrected during the build, and the final versions have not been run again from start to finish on a clean machine.

## Differences from the guide

- The OUs have a `LAB-` prefix so they are not confused with the built-in Users and Computers containers.
- The Hyper-V lab uses one subnet. VLANs and routing are only in the Packet Tracer model.
- The gateway `192.168.10.1` is set in the Hyper-V lab, but nothing uses that address because the switch is private.

## Known limits

- Both Windows versions are time-limited evaluations, and the VMs cannot activate without internet access. `PC01` already shows "Windows License is expired".
- This is a learning lab with one domain controller, no backups and no Windows updates. It is not a production design.

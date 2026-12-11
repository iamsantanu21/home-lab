# Step-by-step guide

How to build this lab by hand, with a picture for most steps.

**About the pictures:** they come from the finished lab, which was built with the scripts in [`scripts/`](../scripts). Some windows therefore already show the final result, such as a role marked "Installed". The clicking steps below are the manual way to reach the same setup. If you prefer the scripts, use the order in the [README](../README.md#run-it-yourself).

## Contents

**Part 1: Windows domain in Hyper-V**

1. [Get ready](#1-get-ready)
2. [Create the private network](#2-create-the-private-network)
3. [Create the server VM and install Windows Server](#3-create-the-server-vm-and-install-windows-server)
4. [Name the server and set a fixed IP address](#4-name-the-server-and-set-a-fixed-ip-address)
5. [Install the roles](#5-install-the-roles)
6. [Create the domain](#6-create-the-domain)
7. [Check DNS](#7-check-dns)
8. [Set up DHCP](#8-set-up-dhcp)
9. [Create the client VM and install Windows 10](#9-create-the-client-vm-and-install-windows-10)
10. [Join PC01 to the domain](#10-join-pc01-to-the-domain)
11. [Create OUs, groups and users](#11-create-ous-groups-and-users)
12. [Block Control Panel with Group Policy](#12-block-control-panel-with-group-policy)
13. [Test as the staff user](#13-test-as-the-staff-user)

**Part 2: Network in Packet Tracer**

14. [Place and connect the devices](#14-place-and-connect-the-devices)
15. [Configure the switch](#15-configure-the-switch)
16. [Configure the router](#16-configure-the-router)
17. [Set up the server](#17-set-up-the-server)
18. [Test from PC01](#18-test-from-pc01)

---

# Part 1: Windows domain in Hyper-V

## 1. Get ready

You need:

- Windows 10 or 11 **Pro** with 8 GB of RAM or more, and about 60 GB free
- The **Windows Server 2022** and **Windows 10 Enterprise** evaluation ISOs from the Microsoft Evaluation Center

Turn on Hyper-V:

1. Press **Start**, type `Turn Windows features on or off` and open it.
2. Tick **Hyper-V** and select **OK**.
3. Restart when asked.

## 2. Create the private network

The lab has its own DHCP server, so it must be kept off your home network.

1. Open **Hyper-V Manager** and select your PC on the left.
2. Select **Virtual Switch Manager** on the right.
3. Choose **Private**, then **Create Virtual Switch**.
4. Name it `AD-Lab` and select **OK**.

## 3. Create the server VM and install Windows Server

1. In Hyper-V Manager, select **New > Virtual Machine**.
2. Use these settings:

   | Setting | Value |
   |---|---|
   | Name | `DC01` |
   | Generation | Generation 2 |
   | Startup memory | 2048 MB, with dynamic memory on |
   | Connection | `AD-Lab` |
   | Virtual hard disk | 60 GB |
   | Install from | The Windows Server ISO |

3. Start the VM, connect to it, and press a key when it says "Press any key to boot from CD or DVD".
4. Choose **Windows Server 2022 Standard Evaluation (Desktop Experience)**. Without "Desktop Experience" you get a server with no desktop.
5. Choose **Custom** install, select the empty disk and wait.
6. Set a strong Administrator password when asked.

![Windows Server installing on DC01](images/ad-01-server-setup.png)

## 4. Name the server and set a fixed IP address

A domain controller needs an address that never changes.

Rename it first, because renaming is harder after it becomes a domain controller:

1. In **Server Manager**, select **Local Server**, then the computer name.
2. Select **Change**, enter `DC01` and restart.

Then set the address:

1. Press **Windows + R**, type `ncpa.cpl` and press **Enter**.
2. Right-click **Ethernet** and select **Properties**.
3. Select **Internet Protocol Version 4 (TCP/IPv4)**, then **Properties**.

![Ethernet properties on DC01](images/step-01-network-adapter.png)

4. Select **Use the following IP address** and enter:

   | Field | Value |
   |---|---|
   | IP address | `192.168.10.10` |
   | Subnet mask | `255.255.255.0` |
   | Default gateway | `192.168.10.1` |
   | Preferred DNS server | `192.168.10.10` |

The server uses itself for DNS because it is about to become the DNS server.

## 5. Install the roles

1. In Server Manager, select **Manage > Add Roles and Features**.
2. Select **Next** until you reach **Server Roles**.
3. Tick **Active Directory Domain Services**, **DNS Server** and **DHCP Server**. Select **Add Features** each time it asks.
4. Select **Next** to the end, then **Install**.

![Server roles list](images/step-02-server-roles.png)

This picture was taken afterwards, so the three roles are greyed out and marked "Installed".

## 6. Create the domain

1. In Server Manager, select the **flag** at the top, then **Promote this server to a domain controller**.
2. Choose **Add a new forest** and enter `lab.local` as the root domain name.
3. Leave **DNS server** and **Global Catalog** ticked, and set a recovery (DSRM) password. Keep it somewhere safe.
4. Ignore the warning about DNS delegation. It is normal for a new private domain.
5. Check that the NetBIOS name is `LAB`.
6. Select **Next** to the end, then **Install**. The server restarts by itself.

**Do not turn the VM off or reset it during this step.** A hard reset here damaged the domain in this lab, and it had to be created again. See [problem 1 in the troubleshooting log](troubleshooting.md#1-a-hard-reset-damaged-the-new-domain-controller).

After the restart, sign in as `LAB\Administrator`. Server Manager should show AD DS, DHCP and DNS:

![Server Manager after the domain was created](images/ad-02-server-manager.png)

## 7. Check DNS

1. In Server Manager, select **Tools > DNS**.
2. Open **DC01 > Forward Lookup Zones**.
3. Check that both `lab.local` and `_msdcs.lab.local` are there. They can take a few minutes to appear.

![DNS Manager](images/ad-04-dns-manager.png)

`PC01` appears in this list only after step 10.

For a fuller check, open PowerShell as administrator and run `dcdiag`.

## 8. Set up DHCP

First, finish the DHCP installation:

1. Select the **flag** in Server Manager, then **Complete DHCP configuration**.
2. Select **Next**, then **Commit**. This authorizes the server in Active Directory.

Then create the address range:

1. Select **Tools > DHCP** and open **dc01.lab.local**.
2. Right-click **IPv4** and select **New Scope**.
3. Enter:

   | Field | Value |
   |---|---|
   | Name | `LAB Clients` |
   | Start and end address | `192.168.10.100` to `192.168.10.200` |
   | Subnet mask | `255.255.255.0` |
   | Router (default gateway) | `192.168.10.1` |
   | Parent domain | `lab.local` |
   | DNS server | `192.168.10.10` |

4. Skip WINS, and choose **Yes** to activate the scope.

**Scope Options** should then show these three entries:

![DHCP scope options](images/step-03-dhcp-options.png)

## 9. Create the client VM and install Windows 10

**On an 8 GB PC:** shut `DC01` down first (**Start > Power > Shut down**) and start it again afterwards.

1. Create a second VM as in step 3, named `PC01`, using the Windows 10 ISO.
2. Start it and choose **Custom** install.

![Windows 10 installing on PC01](images/step-04-windows10-setup.png)

3. Answer the region and keyboard questions.
4. `PC01` has no internet, so choose the option to continue without it and create a local account such as `labadmin`.

## 10. Join PC01 to the domain

Start `DC01` and wait a few minutes, so that DNS is running. Then on `PC01`:

1. Open **Command Prompt** and run:

   ```
   ipconfig /all
   ping 192.168.10.10
   nslookup lab.local
   ```

   The IPv4 address should be between `.100` and `.200`, and the DNS server should be `192.168.10.10`. If not, fix this first. Most failed domain joins are DNS problems.

2. Press **Windows + R**, type `sysdm.cpl` and press **Enter**.
3. On the **Computer Name** tab, select **Change**.
4. Set the computer name to `PC01` if it is not already.
5. Under **Member of**, choose **Domain**, enter `lab.local` and select **OK**.
6. Sign in as `LAB\Administrator` when asked. You should see "Welcome to the lab.local domain".
7. Restart `PC01`.

On `DC01`, **DHCP > Address Leases** now lists the PC:

![DHCP lease for PC01](images/ad-05-dhcp-console.png)

## 11. Create OUs, groups and users

On `DC01`, open **Tools > Active Directory Users and Computers**.

**Organizational units**

1. Right-click **lab.local** and select **New > Organizational Unit**.
2. Enter `LAB-Users` and select **OK**.
3. Repeat for `LAB-Computers` and `LAB-Admins`.

![Creating an OU](images/step-05-new-ou.png)

**Groups**

1. Right-click **LAB-Users** and select **New > Group**.
2. Create `GG-Staff`, leaving it as **Global** and **Security**.
3. Repeat for `GG-IT-Admins`.

**Users**

1. Right-click **LAB-Users** and select **New > User**.
2. Enter John Doe with the logon name `jdoe`, then select **Next**.

![Creating the user jdoe](images/step-06-new-user.png)

3. Set a password and finish.
4. In **LAB-Admins**, create Anna Smith with the logon name `asmith`.
5. Right-click each user and select **Add to a group**. Put `jdoe` in `GG-Staff` and `asmith` in `GG-IT-Admins`.

**Move the computer**

Open the built-in **Computers** folder, right-click `PC01`, select **Move** and choose **LAB-Computers**.

The `LAB-Users` OU should look like this:

![LAB-Users OU](images/ad-03-users-and-computers.png)

## 12. Block Control Panel with Group Policy

1. Open **Tools > Group Policy Management**.
2. Open **Forest > Domains > lab.local**.
3. Right-click **LAB-Users** and select **Create a GPO in this domain, and Link it here**.
4. Name it `LAB - Block Control Panel`.

![The policy linked to LAB-Users](images/ad-06-group-policy.png)

5. Right-click the new policy and select **Edit**.
6. Open **User Configuration > Policies > Administrative Templates > Control Panel**.

![Control Panel settings in the policy editor](images/step-07-policy-list.png)

7. Double-click **Prohibit access to Control Panel and PC settings**.
8. Select **Enabled**, then **OK**.

![The setting turned on](images/step-08-policy-enabled.png)

The policy is linked to `LAB-Users` only, so it affects `jdoe` but not `asmith`, who is in `LAB-Admins`.

## 13. Test as the staff user

1. On the `PC01` sign-in screen, select **Other user** and sign in as `LAB\jdoe`.

![jdoe signing in to PC01](images/step-09-jdoe-sign-in.png)

2. Open **Command Prompt** and check the account, address and DNS:

![Domain check on PC01](images/ad-07-pc01-domain-joined.png)

3. Run `gpresult /r`. `LAB - Block Control Panel` should be under **Applied Group Policy Objects**. If it is missing, run `gpupdate /force`, sign out and sign in again.
4. Try to open **Control Panel**. Windows should refuse:

![Control Panel blocked](images/ad-08-control-panel-blocked.png)

The Windows domain is finished.

---

# Part 2: Network in Packet Tracer

This part models the same office with servers and clients in separate VLANs. It is a separate simulation and is not connected to the VMs. The finished file is [`ad-lab-network.pkt`](../packet-tracer/ad-lab-network.pkt).

## 14. Place and connect the devices

Add one 2911 router, one 2960 switch, one server and two PCs. Connect them with straight-through copper cables:

| From | To |
|---|---|
| `R1` Gi0/0 | `SW1` Gi0/1 |
| `DC01` Fa0 | `SW1` Fa0/1 |
| `PC01` Fa0 | `SW1` Fa0/11 |
| `PC02` Fa0 | `SW1` Fa0/12 |

![Topology](images/pt-01-topology.png)

The link to the router stays red until step 16, because router ports are off by default.

## 15. Configure the switch

Select `SW1`, open the **CLI** tab and enter the commands from [`SW1.txt`](../packet-tracer/configs/SW1.txt). They:

- create VLAN 10 (SERVERS) and VLAN 20 (CLIENTS)
- put the server's port in VLAN 10 and the PCs' ports in VLAN 20
- make Gi0/1 a trunk, so one cable carries both VLANs to the router

Check it with `show vlan brief` and `show interfaces trunk`:

![VLANs and trunk](images/pt-04-switch-vlans-trunk.png)

## 16. Configure the router

On `R1`, answer **no** if it offers the setup dialog. Then enter the commands from [`R1.txt`](../packet-tracer/configs/R1.txt). They:

- turn on Gi0/0
- give each VLAN a gateway: `192.168.10.1` and `192.168.20.1`
- add `ip helper-address 192.168.10.10`, which passes DHCP requests from the clients to the server

Check it with `show ip interface brief`:

![Router interfaces](images/pt-05-router-interfaces.png)

## 17. Set up the server

Select `DC01`.

1. In **Desktop > IP Configuration**, set the address `192.168.10.10`, mask `255.255.255.0`, gateway `192.168.10.1` and DNS server `192.168.10.10`.
2. In **Services > DHCP**, turn the service **On**, fill in the pool as shown, and select **Add**:

![DHCP pool](images/pt-02-dhcp-pool.png)

3. In **Services > DNS**, turn the service **On** and add A records for `lab.local` and `dc01.lab.local`, both pointing to `192.168.10.10`:

![DNS records](images/pt-03-dns-records.png)

## 18. Test from PC01

1. In **Desktop > IP Configuration** on both PCs, select **DHCP**. Each should get a `192.168.20.x` address.
2. In **Desktop > Command Prompt** on `PC01`, run `ipconfig` and `ping lab.local`:

![Address and ping test](images/pt-06-pc01-dhcp-ping.png)

3. Run `nslookup dc01.lab.local` and `tracert 192.168.10.10`. The first hop should be the router, `192.168.20.1`:

![DNS lookup and route](images/pt-07-pc01-dns-tracert.png)

The first ping may lose a packet while the devices find each other. Run it again before you start troubleshooting.

---

If something does not work, check the [troubleshooting log](troubleshooting.md).

# Secure GPU Studio on Google Cloud

Terraform for an on-demand NVIDIA L4 workstation on Google Cloud that runs
[ComfyUI](https://github.com/comfyanonymous/ComfyUI) for AI image and video work.
It has no public IP, is reachable only through Identity-Aware Proxy, and is split
into two Terraform stacks so the expensive compute can be torn down at any time
without touching the data, the encryption keys or the backups.

**Topics:** terraform, google-cloud, iap, os-login, cloud-kms, cloud-nat, shielded-vm, zero-trust, infrastructure-as-code

## Architecture

```mermaid
flowchart LR
    you["Engineer laptop<br/>gcloud + IAP tunnel"]
    internet(("Internet<br/>packages, models"))

    subgraph gcp["Google Cloud project"]
        iap["Identity-Aware Proxy<br/>35.235.240.0/20"]

        subgraph vpc["Dedicated VPC network, flow logs on"]
            fw{{"Firewall<br/>tcp/22 from IAP range only"}}
            vm["Studio VM<br/>g2-standard-4 + 1x L4 GPU<br/>Shielded VM, OS Login<br/>no public IP"]
            nat["Cloud Router + Cloud NAT<br/>outbound only"]
        end

        sa["Service account<br/>log + metric writer only"]

        subgraph persistent["Persistent stack (separate state)"]
            secret["Secret Manager<br/>container only"]
            kms["Cloud KMS key<br/>90-day rotation"]
            snap["Weekly snapshots<br/>28-day retention"]
            disk[("Data disk<br/>models + outputs")]
        end

        state[("GCS bucket<br/>Terraform state, versioned")]
    end

    you -->|"SSH and port 8188<br/>over IAP"| iap --> fw --> vm
    vm --> nat --> internet
    vm -.->|"runs as"| sa
    vm ==> disk
    snap -->|"backs up"| disk
    kms -.->|"encrypts"| snap
    secret ~~~ kms
    persistent ~~~ state
```

The bold arrow is the VM mounting the persistent data disk. Dotted arrows are identity and encryption relationships.

## Design decisions

| Decision | Reason |
|---|---|
| Dedicated VPC with one subnet and flow logs | Google's default network allows SSH and RDP from the internet and has a subnet in every region. This one has a single subnet, no open rules, and records connections |
| No public IP on the VM | Nothing on the internet can initiate a connection to it |
| SSH only from Google's IAP range | Access is tied to a Google identity and IAM, and port 22 is never open to the internet |
| OS Login enabled | SSH access is granted and revoked through IAM instead of keys left in metadata |
| Cloud NAT for egress | The VM can install packages and download models with no inbound path |
| Dedicated service account | Avoids the default compute account, which has Editor on the project. This one can only write logs and metrics |
| Shielded VM | Secure boot, vTPM and integrity monitoring protect against boot-level tampering |
| Data disk read as a `data` source | `terraform destroy` on the compute stack cannot delete models or outputs |
| Separate persistent stack | Backups, keys and secrets live in their own state, so a teardown of compute never removes them |
| `prevent_destroy` on the KMS key | Guards against accidental key deletion, which would make encrypted data unrecoverable |
| Secret value kept out of Terraform | Only the secret's container is managed in code. The value is added by hand and never lands in state |
| Remote state in a private, versioned GCS bucket | State is not on a laptop and earlier versions can be recovered |
| `running` variable | Stops GPU billing while keeping the VM definition, so restarting takes one apply |
| Optional CMEK on the boot disk | Set `boot_disk_kms_key` to encrypt the boot disk with your own rotating key instead of Google-managed encryption |
| ComfyUI tunnel binds to `localhost` | Other devices on the same network cannot reach the tunnel. A variable allows a wider bind for jump-box setups |
| Data disk group-writable, not world-writable | Only OS Login admins can write to `/mnt/data`, instead of every local user |
| OS Login with 2-Step Verification project-wide, project SSH keys blocked on the VM | SSH access follows Google accounts and IAM roles, and needs a second factor. A key pasted into project metadata cannot reach the VM. Turn on 2-Step Verification on your Google account before applying |

## Repository layout

```
.
├── main.tf                    # VM, service account, firewall, router and NAT
├── network.tf                 # Dedicated VPC and subnet with flow logs
├── variables.tf
├── outputs.tf                 # Ready-to-run IAP SSH and tunnel commands
├── backend.tf                 # GCS remote state, prefix "studio"
├── versions.tf
├── terraform.tfvars.example
├── persistent/                # Long-lived resources, separate state
│   ├── main.tf                # Weekly snapshot schedule for the data disk
│   ├── kms.tf                 # Key ring, rotating key, Secret Manager container
│   ├── outputs.tf             # KMS key ID for the studio stack
│   ├── backend.tf             # GCS remote state, prefix "persistent"
│   ├── variables.tf
│   └── versions.tf
└── scripts/
    └── bootstrap-comfyui.sh   # Installs ComfyUI onto the persistent disk
```

## Prerequisites

- A Google Cloud project with billing enabled and a budget alert set
- Quota for one NVIDIA L4 GPU in your chosen zone
- A persistent disk you created by hand, in the same zone as the VM
- A boot image with NVIDIA drivers installed
- A GCS bucket for Terraform state (update the bucket name in both `backend.tf` files)
- Terraform 1.5 or later, and the gcloud CLI signed in

## Usage

Create the persistent stack first. It only needs to be applied once.

```bash
cd persistent
terraform init
terraform apply -var project_id=YOUR_PROJECT -var data_disk_name=YOUR_DISK
cd ..
```

Then bring up the studio.

```bash
cp terraform.tfvars.example terraform.tfvars   # fill in your values
terraform init
terraform plan
terraform apply
```

Connect and start working.

```bash
# first time only: copy the bootstrap script up, then run it on the VM
gcloud compute scp scripts/bootstrap-comfyui.sh spectral-workstation:~ \
  --zone us-central1-a --tunnel-through-iap
$(terraform output -raw ssh_command)
bash ~/bootstrap-comfyui.sh
exit

# from your laptop, forward ComfyUI and open http://localhost:8188
$(terraform output -raw comfyui_tunnel_command)
```

The tunnel listens on `localhost` only. If you run Terraform and gcloud on a jump
box and browse from another machine, set `tunnel_bind_address` in your tfvars, and
make sure that network is one you trust.

### Optional: encrypt the boot disk with your own key

```bash
cd persistent && terraform output -raw disk_key_id   # copy this value
cd ..                                                # then add it to terraform.tfvars:
# boot_disk_kms_key = "<the value above>"
terraform apply
```

If the key is later disabled or destroyed, the VM cannot boot from that disk. The
data disk is not re-encrypted in place; moving it to CMEK means a snapshot and a restore.

### First boot after enabling OS Login

OS Login creates a new Linux user derived from your Google account, so files already
on the data disk may belong to an older user. If the new user cannot write to them, run
this once on the VM:

```bash
sudo chown -R "$USER":"$USER" /mnt/data/ComfyUI
```

Stop paying for the GPU without losing anything.

```bash
terraform apply -var running=false   # VM stopped, definition kept
terraform destroy                    # compute removed; disk, keys and backups untouched
```

## Cost

The GPU VM is billed only while it is running. When it is stopped or destroyed,
the remaining charges are the data disk, the boot image, snapshots, the KMS key
and the small state bucket. Set a billing budget before the first apply.

## Roadmap

- Encrypt the data disk with the KMS key (CMEK), via snapshot and restore. The boot disk is already supported through `boot_disk_kms_key`
- Enforce the `compute.vmExternalIpAccess` org policy
- Manage the billing budget and alert in Terraform
- Run `tflint` and `checkov` in CI on every pull request

## Skills demonstrated

Terraform on Google Cloud, zero-trust access with IAP and OS Login, least-privilege
IAM, network egress control with Cloud NAT, Cloud KMS key management, Secret
Manager, remote state management, backup policy and cost control for GPU workloads.

## Author

Brian R. Gibson, cybersecurity engineer and U.S. Marine Corps veteran. [LinkedIn](https://linkedin.com/in/brian-gibson-317ba286)

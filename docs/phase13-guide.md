# Phase 13: Jenkins, SonarQube, Nexus and Ansible

## Scope and architecture

This phase adds a small Maven WAR application in `auth-svc/`, a Jenkins pipeline in the repository root, a standalone Terraform lab in `terraform/phase13/`, and Ansible roles under `ansible/`. Terraform creates an isolated VPC with one public subnet and Internet Gateway (no NAT Gateway), plus one Ubuntu 24.04 EC2 host (default `t3.xlarge`, encrypted 100 GiB gp3 volume); Ansible configures Jenkins, Docker-hosted SonarQube with PostgreSQL, Nexus, Tomcat 10, Nginx, Java and the host firewall. SonarQube, Nexus, Jenkins and Tomcat bind to loopback; Nginx is the only web entry point and its HTTP access is restricted to the operator CIDR. GitHub webhook ranges are optional and separately configurable.

The EC2 host, public IPv4 address and EBS volume incur charges. Review the plan, use the lab only when needed, and destroy it after the exercise. This stack defaults to a 16 GiB `t3.xlarge`; some Free Tier-only AWS accounts reject larger instance types. A 2 GiB Free Tier type is too small for Jenkins, SonarQube, Nexus and Tomcat together.

## Prepare and provision the temporary host

Generate the lab SSH key pair and set your current public IPv4 CIDR as `/32`. Terraform registers the public key in EC2; the private key stays local and ignored by Git:

```sh
cd terraform/phase13
ssh-keygen -t ed25519 -f phase13-ansible -N '' -C visionhive-phase13
chmod 600 phase13-ansible
cp terraform.tfvars.example terraform.tfvars
# Set admin_cidr in terraform.tfvars. Keep the CIDR narrow.
terraform init
terraform fmt -check
terraform validate
terraform plan -out=phase13.tfplan
terraform show phase13.tfplan
```

Only after reviewing the plan and cost, create the host with `terraform apply phase13.tfplan`. Use Terraform's public IP output to create the Ansible inventory. Do not commit `terraform.tfvars`, plans, state, private keys or vault files.

To enable a GitHub webhook, refresh the current IPv4 `hooks` ranges from GitHub's metadata API and put those ranges in `github_webhook_cidrs` in Terraform variables and in the ignored `ansible/group_vars/all/phase13-local.yml`. The reverse proxy permits these source ranges only on the Jenkins webhook path; other web pages remain operator-only. If the ranges change, update both lists and apply the Terraform and Ansible changes again.

## Configure with Ansible

From the repository root, install the declared collections, copy and edit the inventory, create a vault file with a long random PostgreSQL password, then encrypt it. Use the private key created above in the inventory:

```sh
cd ansible
ansible-galaxy collection install -r requirements.yml
cp inventory.ini.example inventory.ini
# Replace the inventory host; set the key path to ../terraform/phase13/phase13-ansible.
cp group_vars/all/vault.yml.example group_vars/all/vault.yml
# Replace the placeholder with a random password before encrypting.
ansible-vault encrypt group_vars/all/vault.yml
export PHASE13_ADMIN_CIDR=YOUR_PUBLIC_IP/32
ansible-playbook --syntax-check site.yml --ask-vault-pass
ansible-playbook site.yml --ask-vault-pass
ansible-playbook site.yml --ask-vault-pass
```

The second playbook run should report `changed=0` after the initial configuration converges. Confirm the `docker compose` services, `jenkins`, `tomcat10` and `nginx` are active before continuing. The playbook is intended for the Terraform-created Ubuntu 24.04 host.

## First-time tool configuration

Open `http://<public-ip>/` from the operator IP. The reverse proxy exposes Jenkins at `/jenkins/`, SonarQube at `/sonar/`, Nexus at `/nexus/`, and the application at `/auth-svc/health`. These endpoints are HTTP for the restricted, short-lived lab only; do not expose the tools publicly or use real credentials on an untrusted network.

1. Unlock Jenkins using `/var/lib/jenkins/secrets/initialAdminPassword` on the host. Install suggested plugins when prompted; Ansible also installs Pipeline, GitHub, Credentials Binding, JUnit, Coverage and Sonar plugins. The Jenkins Coverage plugin publishes the JaCoCo report; the Maven JaCoCo check enforces instruction coverage.
2. In **Manage Jenkins → Tools**, add JDK `openjdk-21` at `/usr/lib/jvm/java-21-openjdk-amd64` and Maven `maven-3` at `/usr/share/maven`.
3. In **Manage Jenkins → System**, add a SonarQube installation named `sonarqube`, URL `http://127.0.0.1:9000/sonar`, and a Sonar token credential. Configure SonarQube's webhook to `http://host.docker.internal/jenkins/sonarqube-webhook/` so the quality-gate wait can complete.
4. In Nexus, retrieve the one-time administrator password from `/nexus-data/admin.password` in the Nexus container. Create Maven hosted repositories named `maven-releases` and `maven-snapshots`, then create a publisher user with deploy permission. Store its username and password in Jenkins as a username/password credential with ID `nexus-publisher`.
5. In SonarQube, set the `visionhive-auth-svc` project quality gate to require at least 60% coverage on new code (or configure the equivalent gate for this single-project lab). The Maven JaCoCo check independently enforces a 60% instruction coverage floor.
6. Create a Jenkins Pipeline job using **Pipeline script from SCM**, point it at this Git repository, and select the `main` branch. Set the Jenkins GitHub hook trigger and configure the repository webhook URL as `http://<public-ip>/jenkins/github-webhook/`. Populate the current GitHub webhook CIDRs in both Terraform and Ansible before expecting delivery.

`Jenkinsfile` publishes and deploys only on `main`. It tests and checks coverage, submits analysis, waits for the SonarQube quality gate, publishes the WAR to Nexus, then uses a narrowly scoped sudo helper to install the workspace artifact into Tomcat. The artifact is also served by Tomcat at `/auth-svc/health` after deployment. The helper rejects paths outside Jenkins workspaces.

## Verification and idempotency

Run a build locally (Java 21 and Maven required):

```sh
cd auth-svc
mvn --batch-mode clean verify
```

Verify JaCoCo output at `target/site/jacoco/index.html` and `target/site/jacoco/jacoco.xml`. In Jenkins, confirm the test report, coverage report, threshold and SonarQube quality gate all pass. Confirm a release WAR appears in Nexus and the deployed endpoint responds with `{"service":"auth-svc","status":"ok"}`. To demonstrate a SonarQube gate failure in a throwaway branch, remove the controller test and temporarily lower the Maven property `sonar.coverage.minimum` to `0.0`; that lets analysis reach SonarQube, where its 60% gate should fail. Restore both changes and confirm the pass. Do not lower the threshold on `main`.

After Ansible's second run shows `changed=0`, save the play recap for the phase record. For a GitHub webhook check, inspect the Jenkins job's build cause and GitHub's recent delivery response. A manual build can be used before webhook CIDRs are configured.

## Cleanup

Back up any artifact or report you want to retain, then remove the stack:

```sh
cd terraform/phase13
terraform destroy
```

Destroy also deletes the host's EBS volume and the local Nexus/SonarQube data. Do not rely on the host for durable artifacts.

## Current completion state

Repository implementation is in progress on `feature/phase13-classic-cicd`. No AWS resources have been provisioned and no live playbook idempotency run, Jenkins job, SonarQube quality-gate pass/fail, Nexus upload, Tomcat deployment or GitHub webhook delivery has been claimed yet. Those checks are required before marking the phase complete.

# Self-hosting Grist Webinar 2026

## What is self-hosted Grist?

Self-hosted Grist is a version of Grist that runs on your own servers. There are two flavors of self-hosted Grist: the full edition and Grist Community edition.

The full edition of Grist is a licensed application that can be installed by enterprises on their own infrastructure with our support or hosted on dedicated Grist-managed infrastructure. This edition includes all features enabled for improved security, governance, and collaboration, such as advanced admin controls, automations, email notifications, AI assistance, and more.

The Community edition is the free and open-source core of Grist, with everything you need to open and edit Grist documents, control access, create forms, and much more.

## Why may I want to self-host Grist?

 - Address governance, compliance or data residency requirements
 - Integrate into your organization's SSO
 - Run with extra CPU and memory for more power
 - Create advanced customizations and integrations

## Tutorial: How to self-host Grist using Docker and Docker Compose

There are many ways to get started with self-hosting Grist:

 - [The official Grist Docker images](https://hub.docker.com/r/gristlabs/grist)
 - [Grist Builder Edition](https://support.getgrist.com/install/grist-builder-edition/)
 - [Building Grist from source](https://github.com/gristlabs/grist-core#building-from-source)

For this tutorial, we're going to use the official Grist Docker images to deploy a Grist server to the web using Docker and Docker Compose. We'll cover server provisioning, domains and TLS/SSL certificates, user authentication, sandboxing, and more. By the end of this tutorial, you'll be ready to install and deploy your very own Grist server to the web, and securely collaborate with other members of your organization.

### Step 0: Prerequisites

Before you can install and deploy Grist, you'll need a few things:

 - A server with a public IP that's accessible on the internet
 - A domain name to use for your Grist server (e.g. `mycompany.com`)

You can deploy Grist on a wide range of server hardware and cloud VPS providers, with your preferred domain name and DNS provider. If you already have a server with a domain name pointing to it, skip ahead to [Step 1: Install Grist](#step-1-install-grist).

For this tutorial, we'll be deploying Grist on a server hosted on [Amazon Web Services (AWS)](https://aws.amazon.com/), with a domain registered on [Porkbun](https://porkbun.com/).

#### Setting up the server

To deploy Grist on AWS, you'll need an AWS account. [Sign up for a free AWS account](https://aws.amazon.com/resources/create-account/) if you don't already have one and log in. You may use an AWS Free Tier account for this tutorial.

After logging in, you should be redirected to the [AWS Management Console](https://console.aws.amazon.com/console/home). This is where you can access a range of cloud services provided by AWS. For this tutorial, we will be using the Elastic Compute Cloud (EC2) service. EC2 is a service that allows you to create virtual machines, or instances, that run on the cloud.

> **Note**: Many AWS services, including EC2, are divided up into geographic regions. In the top-right corner of the page, you should see a dropdown labeled **United States (N. Virginia)**. This indicates the active region, which affects what you can see in the AWS Console, and where certain resources like EC2 instances will be created. You can select a different region that's geographically closer to you or your users, or leave it on the default region (N. Virginia, us-east-1). If you ever find yourself in a situation where something isn't appearing in the AWS Console that should be there, check if you're in the right region.

From the AWS Console, type `EC2` in the search bar at the top of the page, and click the result labeled **EC2** to be redirected to the [EC2 Console](https://console.aws.amazon.com/ec2/home#Overview:). Then, click the **Launch instance** button and then **Launch without a walkthrough**.

You should now be on the [Launch an instance page](https://console.aws.amazon.com/ec2/home#LaunchInstances:). Fill in the following fields:

1. **Name**: `grist`
2. **Application and OS Images**: `Ubuntu`
3. **Instance type**: `t3.small`
4. **Key pair (login)**: `Proceed without a key pair`
   > **Note**: For this tutorial, we'll be using EC2 Instance Connect to log in. You can always set up a key pair later.

Then, under **Network settings**:

1. Click the select dropdown beside **Allow SSH traffic from**, and select **Custom**
2. Type `ec2-instance-connect` and click the entry under **Prefix lists** without `ipv6`
3. Check **Allow HTTPS traffic from the internet** and **Allow HTTP traffic from the internet**

Next, under **Configure storage**, change **1x 8 GiB** to **1x 20 GiB** and click the **Launch instance** button. After a few moments, you should see a message that AWS successfully initiated launch of your EC2 instance. Click **View all instances** and confirm that you see a running instance with name `grist`.

Now that we have an EC2 instance set up, there's one last step for us to complete: assigning a static IP address to the instance. Your instance already has a **Public IPv4 address**, which you can see in the **Details** tab of the bottom panel. However, that IP address is dynamically allocated by default, which means that whenever your instance is restarted, it will receive a different IP address. We need a static, unchanging IP address so that we can point a domain name like `mycompany.com` to it.

To assign a static IP address to your instance, open the left panel, and under **Network & Security**, click **Elastic IPs**. Then click the **Allocate Elastic IP address** button, and click **Allocate**. You should now see an IP address listed in the table under **Elastic IP addresses**. Select it and click **Actions**, then **Associate Elastic IP address**, and on the next screen, select your EC2 instance under **Instance** and click **Associate**.

Congratulations, you now have a server that's ready for a domain name to point to. Take note of the IP address that was created; we'll need it for the next step, where we register and configure a domain name to point to your server.

#### Setting up the domain name

A domain name is a human-readable address for a server on the internet, like `google.com`. Since we're deploying Grist as a web server that will be accessed over the internet, we also need a domain name for the server we just created. Typically, you'll do this from a domain name registrar like [GoDaddy](https://www.godaddy.com/) or [Namecheap](https://www.namecheap.com/).

If you already have a domain name and/or registrar that you'd like to use for your Grist server, refer to your domain registrar's documentation on how to add a DNS record for the domain you'd like to use. Then, create a new record with the following values:

1. **Type**: `A`
2. **Host / Name**: Typically, `@` or blank (to use the root domain for Grist, e.g. `example.com`) or `grist` (to use a subdomain for Grist, e.g. `grist.example.com`)
   > **Note**: Refer to your registrar's documentation for the exact value to place here.
3. **IPv4 Address / Value / Answer**: The static IP address you created (e.g. `203.0.113.195`)
4. **TTL**: Default or `600`

Note that the names and terminology above may differ from registrar to registrar.

If you don't already have a domain, here's how you can set one up using [Porkbun](https://porkbun.com/), a low-cost domain registrar:

1. Search for an available domain and add it to your cart
2. On the checkout page, select the period of registration (e.g. 1 year)
   > **Note**: You can skip any additional add-ons and upsells.
3. Finish checking out, creating an account in the process

Then, from the [Domain Management page](https://porkbun.com/account/domainsSpeedy):

1. Click the **DNS** button below your domain's name
2. Click **Add record**, then fill in `grist` for **Host** and the static IP address you created for **IPv4 Address** (e.g. `203.0.113.195`), and click **Add**

Note that any changes you make to DNS configuration can take up to 24 hours (or longer) to fully propagate across the internet.

Congratulations, your domain is now pointing to your Grist server. You're now ready to install Grist on your server.

### Step 1: Install Grist

If you skipped the [setting up the server](#setting-up-the-server) part of [Step 0: Prerequisites](#step-0-prerequisites), open a remote connection to your server using your preferred method (e.g. SSH).

Otherwise, return to the **Instances** page of the AWS EC2 Console, select your `grist` instance, and click **Connect**. Make sure that **EC2 Instance Connect** is selected on the next page, then click **Connect**.

After a few moments, you should see a black window with text starting with "Welcome to Ubuntu". This is a terminal window containing a remote session to your instance. Unlike a graphical user interface (GUI), the way you interact with your server via a terminal is by typing in commands in front of the prompt indicated by the `$` symbol, and hitting Enter/Return.

Now we're ready to install Grist. There are two ways to do this:

* If you've been following along with the AWS setup from [Step 0](#step-0-prerequisites) or are deploying to Ubuntu Server 22.04+, you can install and run Grist with the [automatic install script](#automatic-install-ubuntu-server-2204).
* If you're installing Grist on a non-Ubuntu operating system, or want to install everything manually, step-by-step, follow the instructions under [Manual install](#manual-install).

#### Automatic install (Ubuntu Server 22.04+)

Copy the following command into the terminal and hit Enter/Return:

```sh
sudo /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/gristlabs/self-hosting-grist-webinar-2026/main/install.sh)"
```

The script will ask you for the domain name you set up in [Step 0: Prerequisites](#step-0-prerequisites) (e.g. `grist.example.com`), which will be used to automatically issue/renew TLS certificates from Let's Encrypt. After confirming you want to run the script, it will:

1. Install Docker and Docker Compose, and grant your user the necessary permissions to use it without `sudo`
   > **Note:** You must log out and back in to a new session before the permission changes take effect.
2. Download the Docker Compose setup, and the rest of the files, from this repository into a directory named `grist` (e.g. `/home/ubuntu/grist`)
3. Download and start Grist and the rest of the services included in the Docker Compose setup (Traefik, Redis)

The script can take a few minutes to complete. After it's done, you should see a line starting with "Grist is running" prompting you to visit your server URL to continue setup.

#### Manual install

First, install Docker Engine and the Docker Compose plugin by following [Docker's installation instructions](https://docs.docker.com/engine/install/) for your operating system. Then, follow the [post-installation steps](https://docs.docker.com/engine/install/linux-postinstall/) to grant your user the necessary permissions to use Docker without `sudo`, and log out and log back in for the permissions to take effect.

Next, download this repository into a directory named `grist`:

```sh
git clone https://github.com/gristlabs/self-hosting-grist-webinar-2026.git grist
cd grist
```

Grist needs to be configured with a few environment variables before it can run. Copy the template for the environment variables to `.env`, and open it in a text editor of your choice, such as `nano`, `emacs`, or `vim`:

```sh
cp env-example .env
nano .env
```

Fill in the following values and save the file:

- `GRIST_DOMAIN`: The domain name you set up in [Step 0: Prerequisites](#step-0-prerequisites) (e.g. `grist.example.com`)
- `GRIST_SESSION_SECRET`: A secure, random string. You can generate one with `openssl rand -hex 32`.

> **Note**: `PERSIST_DIR` is pre-filled to point to `persist` in the `grist` directory. This is where Grist documents and other server data will be stored. You may change this setting to store data in a different location.

Then, start Grist using Docker Compose:

```sh
docker compose up -d
```

You should see Grist, Redis, and Traefik start up.

### Step 2: Set up Grist

Grist should now be installed and running, and we're ready to finish setting it up. In this step, we'll sign in with the boot key, walk through the Quick setup wizard, including setting up authentication and sandboxing, and put the server in service.

#### Log in with the boot key

First, visit your Grist domain in a browser (e.g. `https://grist.example.com`). You should see a page asking for a boot key.

> **Note**: It can take a few minutes for your server's TLS/SSL certificate to be issued by Let's Encrypt. During this time, your browser may show a security warning when visiting your domain. If that happens, wait a few minutes and refresh the page.

If you used the automatic install script, the boot key can be found at the end of its output. If you installed manually, or if the key has scrolled out of view in your terminal, you can also find it in the logs:

```sh
cd ~/grist
docker compose logs grist
```

Look for a banner near the top of the output:

```
┌──────────────────────────────────────────┐
│                                          │
│   BOOT KEY: ••••••••••••••••••••••••••   │
│                                          │
│   Use this key at /boot to sign in.      │
│                                          │
└──────────────────────────────────────────┘
```

Paste the key into the page and click **Check key**.

Grist will then ask for the email address to use for the admin account. Enter an email address and click **Continue**.

After signing in with the boot key, you'll be taken to the Quick setup wizard, which walks you through setting up common things your Grist server needs before it's ready for use. All of these settings can be changed later from the Admin Panel.

#### Server

The server step has two settings:

* The **Base URL** is the address users will type into their browser to access Grist. It should already be filled in with your domain (e.g. `https://grist.example.com`). Click **Test URL** to have Grist check that it can reach itself at that address, then click **Confirm URL**.

* The **Edition** chooses between the full edition of Grist and Grist Community edition. The full edition adds automations, email notifications, AI assistance, and more, and comes with a 30-day trial. You can switch editions at any time from the Admin Panel. Pick one of the two options, then click **Apply and Continue**.

#### Sandboxing

The sandboxing step lets you pick a document sandboxing option. Grist runs user formulas as Python code. Sandboxing isolates this execution to protect your server. Without it, document formulas can access the full system.

In most cases, you should leave this setting on the recommended option: gVisor. If gVisor is not available, pick one of the other available options. Then click **Apply and Continue**.

#### Authentication

The authentication step lets you pick how people sign in to your Grist server.

If you don't have a preferred authentication method, we recommend **Sign in with getgrist.com**. Users sign in to your Grist server with their account on getgrist.com, the cloud version of Grist. User registration, password resets, and more are all handled by getgrist.com, while your documents and data stay on your server.

To set it up:

1. Under **Sign in with getgrist.com**, click **Configure**
2. Click **Register your Grist server**. This opens a page on getgrist.com in a new tab.
3. Log in or register for an account if prompted
4. On the **Register your Grist server** page:
   - Enter a **Server name** that your users will recognize
   - Confirm the **Server URL** matches the URL of your Grist server
5. Click **Register**
6. Click **Copy secret** and return to the previous tab, or click **Return to Admin Panel**
7. Paste the secret you copied and click **Configure**

> **Note**: Make sure that you can sign in to an account on getgrist.com with an email matching the admin email you picked earlier. If you need to change the admin email, you can click **Change installation admin** to change the admin before getgrist.com authentication goes into effect.

Then click **Apply and Continue**.

#### Backups

The backups step includes instructions on configuring off-site backups to an external service such as S3 or Azure Blob Storage.

We won't be covering backups in this tutorial, but you can pick any option to get information on how to enable it. Refer to the [Self-hosted Grist page](https://support.getgrist.com/self-managed/) in the [Grist Help Center](https://support.getgrist.com/) for more information on backups.

Once you're done, click **Continue**.

#### Apply and go live

Finally, the apply & restart step lets you pick default permissions for your installation:

- **Locked down**: Only administrators can create team sites, personal sites are off, and there's no anonymous access
- **Recommended**: Personal sites and anonymous viewing are on, and team site creation is off. This is the default.
- **Open**: Everything is on

You can also help us improve Grist by answering a few quick questions, and opt in to receiving occasional emails about new releases and security notices.

Once you've picked a preset, click **Apply and go live!** to put Grist in service and make it available to users. Then click **Back to installation** to return to the home page of your Grist server.

#### Verify

If you configured getgrist.com authentication, visiting your Grist domain (e.g. `https://grist.example.com`) after logging out should now redirect you to getgrist.com to sign in.

To confirm that everything on your server is working, open the Admin Panel by clicking **Admin Panel** in the left panel, under **Grist Resources**. You can also access the Admin Panel via the user menu in the top-right corner. This is where you can check on the status of your installation, revisit any of the settings you configured, or go through them again from the beginning by clicking **Quick setup** in the left panel, under **Settings**.

We recommend removing the boot key after you've verified authentication is working and you're able to sign in to the admin account using your chosen login method. To do this, go to **Security Settings** and click **Boot key**, and then click **Remove boot key**. If you're ever locked out of admin access to your Grist server, you can always set your own boot key and recover access to your server by visiting the `/boot` page.

Congratulations, you now have your very own Grist server ready for you to create documents and securely collaborate with other members of your team.

## Next steps

We didn't cover everything in this tutorial. The [Self-hosted Grist](https://support.getgrist.com/self-managed/) page in the Grist Help Center covers everything else you may want to set up, including:

- **Snapshots and external attachments**: Keep versions of every document and their attachments in object storage, such as S3 and Azure Blob Storage
- **Authentication**: Connect your own identity provider to Grist using OpenID Connect (OIDC) or SAML
- **Email notifications**: Send invitation and notification emails via your email provider's SMTP configuration
- **Webhooks**: Allow specific or all domains for outbound webhooks
- **And much more**

If you chose the full edition of Grist and are interested in using it beyond the 30-day trial, you can [contact us](https://www.getgrist.com/pricing/#your-servers) for an activation key. Free keys are available for qualifying self-hosters.

You can also join the [Grist community on Discord](https://discord.gg/MYKpYQ3fbP), where the `#self-hosting-questions` channel is a friendly place to ask for help if you get stuck.

Here are some common commands you may want to run from the `grist` directory to manage your Grist server:

```sh
docker compose ps                            # Check status
docker compose logs grist                    # View logs
docker compose restart                       # Restart Grist
docker compose down                          # Stop Grist
docker compose up -d                         # Start Grist again
docker compose pull && docker compose up -d  # Upgrade Grist
```

 You can [learn more about using Docker](https://www.docker.com/101-tutorial/) and [Docker Compose](https://docs.docker.com/compose/gettingstarted/) to manage and extend your setup and configuration, or explore other ways to self-host Grist, including:

 - [Grist Builder Edition](https://support.getgrist.com/install/grist-builder-edition/)
 - [Building Grist from source](https://github.com/gristlabs/grist-core#building-from-source)

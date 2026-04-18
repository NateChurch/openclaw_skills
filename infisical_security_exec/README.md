# OpenClaw Infisical Secret Exec Script

## Summary
This file allows OpenClaw to natively access a self-hosted Infisical instance using the `exec` provider. It natively formats the required OpenClaw JSON payload and logs requests to `/tmp/infisical-resolver.log` for easy auditing. It allows for native use of infisical secrets directly in the openclaw.json while only installing infisical.

---

## 1. Prerequisites: Install Infisical CLI
The wrapper script relies on the Infisical CLI to handle the cryptographic fetching. Install it on your gateway machine (Debian/Ubuntu example):

```bash
curl -1sLf '[https://dl.cloudsmith.io/public/infisical/infisical-cli/setup.deb.sh](https://dl.cloudsmith.io/public/infisical/infisical-cli/setup.deb.sh)' | sudo -E bash
sudo apt-get update && sudo apt-get install -y infisical
```

## 2. Setup the Infisical Agent
To avoid hardcoding long-lived tokens, set up the Infisical Machine Identity Agent to continuously rotate a short-lived access token into `/tmp/infisical-token`.

Create a systemd service for the agent (`/etc/systemd/system/infisical-agent.service`):
```ini
[Unit]
Description=Infisical Agent
After=network.target

[Service]
Type=simple
# Replace with your specific agent auth command
ExecStart=/usr/bin/infisical agent --clientId="YOUR_CLIENT_ID" --clientSecret="YOUR_CLIENT_SECRET" --out-file="/tmp/infisical-token"
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
```

Enable and start the agent:
```bash
sudo systemctl daemon-reload
sudo systemctl enable --now infisical-agent.service
```

## 3. Configuration

Create a `.env` file at `~/.openclaw/infisical_gateway.env` to tell the resolver script where to look. 

```env
# Point OpenClaw to the token the Agent is maintaining
INFISICAL_TOKEN_PATH=/tmp/infisical-token
INFISICAL_DOMAIN=https://your_infisical_instance
INFISICAL_PROJECT_ID=your_project_id_here
INFISICAL_ENV=prod
```

## 4. Install the Executable Script
Copy the `infisical-resolver.js` script to your local binaries folder and ensure it is executable. OpenClaw strictly enforces that the user running the gateway must own this file.

```bash
mkdir -p ~/.local/bin
cp infisical-resolver.js ~/.local/bin/infisical-resolver.js

# Give ownership to the current user and make it executable
sudo chown $USER:$USER ~/.local/bin/infisical-resolver.js
chmod +x ~/.local/bin/infisical-resolver.js
```

## 5. Configure OpenClaw
Update your `openclaw.json` to route secrets through the new resolver. The `jsonOnly: true` flag is strictly required for this to work.

```json
{
  "secrets": {
    "providers": {
      "infisical": {
        "source": "exec",
        "command": "/home/nate/.local/bin/infisical-resolver.js",
        "jsonOnly": true,
        "allowSymlinkCommand": true
      }
    }
  }
}
```

Once defined, you can pull secrets natively anywhere in your configuration:
```json
"tokenRef": {
  "source": "exec",
  "provider": "infisical",
  "id": "DISCORD_BOT_TOKEN"
}
```

---

## 6. Systemd Node Path Setup
OpenClaw requires the Node binary path to be strictly defined. You can either hardcode your node path at the top of the JS script, or use the included utility script.

**Option A: Node path at top of JS**
```javascript
#!/home/nate/.nvm/versions/node/v22.22.2/bin/node
const { execSync } = require('child_process');
const fs = require('fs');
// ...
```

**Option B: Run `set-service-path.sh`**
This script finds your `openclaw-gateway.service` and ensures the `NODE` bin is explicitly configured in the environment.
```bash
chmod +x set-service-path.sh
bash set-service-path.sh

# Apply changes to the daemon
sudo systemctl daemon-reload
sudo systemctl restart openclaw-gateway.service
```

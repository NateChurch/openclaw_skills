#!/usr/bin/env node

const { execSync } = require('child_process');
const fs = require('fs');

// 1. Read the incoming stdin payload from OpenClaw
const stdinBuffer = fs.readFileSync(0); 
const requestPayload = JSON.parse(stdinBuffer.toString());
// OpenClaw sends: { "protocolVersion": 1, "provider": "infisical", "ids": ["DISCORD_BOT_TOKEN"] }

// Log the request for tracking 
const logPath = '/tmp/infisical-resolver.log';
const timestamp = new Date().toISOString();
const requestedSecrets = requestPayload.ids.join(', ');

try {
    fs.appendFileSync(logPath, `[${timestamp}] OpenClaw requested: ${requestedSecrets}\n`);
} catch (logError) {
    // Fail silently if logging fails, so we don't crash the actual secret resolution
}

// 2. Load the environment variables manually so we bypass OpenClaw's stripping
const envPath = require('path').join(require('os').homedir(), '.openclaw/infisical_gateway.env');
const envFile = fs.readFileSync(envPath, 'utf-8');
const env = {};
envFile.split('\n').forEach(line => {
    if (line && line.includes('=')) {
        const [key, ...rest] = line.split('=');
        env[key.trim()] = rest.join('=').trim();
    }
});

// 3. Read the live token that the agent generates
const token = fs.readFileSync(env.INFISICAL_TOKEN_PATH, 'utf-8').trim();

const responsePayload = {
    protocolVersion: 1,
    values: {},
    errors: {}
};

// 4. Loop through the requested IDs and ask Infisical for each one
const infisicalBin = require('path').join(require('os').homedir(), '.local/bin/infisical');
for (const id of requestPayload.ids) {
    const cmd = `"${infisicalBin}" secrets get "${id}" --plain --domain "${env.INFISICAL_DOMAIN}" --projectId "${env.INFISICAL_PROJECT_ID}" --env "${env.INFISICAL_ENV}" --token "${token}"`;
    
    try {
        // Execute the CLI and capture the output string
        const result = execSync(cmd, { encoding: 'utf-8', stdio: ['pipe', 'pipe', 'pipe'] });
        
        // Map the result directly to the requested ID
        responsePayload.values[id] = result.trim();
    } catch (error) {
        // If Infisical fails, tell OpenClaw it was not found
        responsePayload.errors[id] = { message: "Secret not found or failed to fetch" };
    }
}

// 5. Output the strictly formatted JSON to stdout
console.log(JSON.stringify(responsePayload));



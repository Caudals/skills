# Security

## Reporting a vulnerability

Please report security issues privately, never in a public issue or pull request:

- use **Report a vulnerability** on this repository's **Security** tab (GitHub private vulnerability reporting), or
- email hello@caudals.com with "Security" in the subject.

We reply within two working days. This covers the skills in this repository and the Caudals customer API they describe (`api.caudals.com`).

## Handling keys

- A Caudals API key (`caudals_sk_…`) belongs in your shell environment or your CI secrets. Never commit it, paste it into an issue or share it in chat.
- Give each key only the scopes it needs, and one key to each service.
- If a key may have been exposed, revoke it at once in **Settings**, **API keys** and create a new one.
- The helper script sends the key only to `https://api.caudals.com` and refuses any other address.

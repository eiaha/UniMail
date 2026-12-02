# Security Policy

## Local-First Privacy Architecture

UniMail is designed as a 100% local-first desktop email client:

- **Zero Relay Servers**: UniMail connects directly from your device to your email provider's IMAP/SMTP/OAuth endpoints.
- **Local Encrypted Vault**: Passwords and OAuth tokens are encrypted at rest with AES-256-GCM (`0600` file permissions).
- **Sandboxed Email Rendering**: Incoming HTML emails are rendered in script-disabled views with optional tracking pixel and remote image blocking.
- **Verified Updates**: Built-in update checks verify package SHA-256 checksums before launching installers.

## Reporting a Vulnerability

If you discover a security vulnerability in UniMail, please **do not** open a public issue with exploit details. Instead, report it privately via GitHub Security Advisories on this repository so we can investigate and release a fix promptly.

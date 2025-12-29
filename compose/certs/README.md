# smtp4dev TLS materials

The certificates in this directory are generated via `scripts/generate-smtp4dev-certs.sh`.

Contents (ignored from git via `.gitignore`):

- `smtp4dev-ca.pem` and `.key`: local CA certificate/key reused across runs.
- `smtp4dev.pem` / `.key`: server certificate and key signed by the local CA.
- `smtp4dev.pfx`: optional bundle useful for importing into browsers/mail clients.

To regenerate, run:

```bash
./scripts/generate-smtp4dev-certs.sh
```

Then restart the compose stack so smtp4dev and the API mount the updated files.

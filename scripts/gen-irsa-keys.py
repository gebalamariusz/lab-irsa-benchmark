#!/usr/bin/env python3
"""
Generate RSA keypair + JWKS + OIDC discovery JSON dla IRSA self-hosted.

Output (do ../keys/):
  sa-signer.key             - RSA private key (PKCS8 PEM, K3s API server signing)
  sa-signer.pub             - RSA public key (PEM)
  jwks.json                 - JWKS format (publishuje sie w S3)
  openid-configuration.json - OIDC discovery doc

Usage:
  python scripts/gen-irsa-keys.py [--issuer https://...]

Wymaga: cryptography (pip install cryptography)
"""
import argparse
import base64
import hashlib
import json
import sys
from pathlib import Path

try:
    from cryptography.hazmat.primitives.asymmetric import rsa
    from cryptography.hazmat.primitives import serialization, hashes
except ImportError:
    print("ERROR: brak 'cryptography'. Zainstaluj: pip install cryptography")
    sys.exit(1)


def b64url(data: bytes) -> str:
    """Base64url bez padding (RFC 7515)."""
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def int_to_b64url(value: int) -> str:
    """Encode int → big-endian bytes → base64url."""
    byte_len = (value.bit_length() + 7) // 8
    return b64url(value.to_bytes(byte_len, "big"))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--issuer", required=True, help="OIDC issuer URL (np. https://lab-irsa-mariusz-oidc-public-2026.s3.eu-central-1.amazonaws.com)")
    parser.add_argument("--output", default="keys", help="Output directory")
    args = parser.parse_args()

    out_dir = Path(args.output).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    print(f"[*] Generating RSA-2048 keypair...")
    private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    public_key = private_key.public_key()

    # Save private key (PKCS8 PEM, K3s API server signing key)
    priv_pem = private_key.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )
    (out_dir / "sa-signer.key").write_bytes(priv_pem)
    (out_dir / "sa-signer.key").chmod(0o600)
    print(f"[+] {out_dir / 'sa-signer.key'} (private)")

    # Save public key (PEM)
    pub_pem = public_key.public_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    (out_dir / "sa-signer.pub").write_bytes(pub_pem)
    print(f"[+] {out_dir / 'sa-signer.pub'} (public)")

    # JWKS - JSON Web Key Set
    pub_numbers = public_key.public_numbers()
    n_b64 = int_to_b64url(pub_numbers.n)
    e_b64 = int_to_b64url(pub_numbers.e)

    # kid = SHA-256 hash publicznego klucza w DER format
    pub_der = public_key.public_bytes(
        encoding=serialization.Encoding.DER,
        format=serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    kid = b64url(hashlib.sha256(pub_der).digest())

    jwks = {
        "keys": [
            {
                "use": "sig",
                "kty": "RSA",
                "kid": kid,
                "alg": "RS256",
                "n": n_b64,
                "e": e_b64,
            }
        ]
    }

    jwks_path = out_dir / "jwks.json"
    jwks_path.write_text(json.dumps(jwks, indent=2))
    print(f"[+] {jwks_path}")

    # OIDC discovery document
    oidc_config = {
        "issuer": args.issuer,
        "jwks_uri": f"{args.issuer}/openid/v1/jwks",
        "response_types_supported": ["id_token"],
        "subject_types_supported": ["public"],
        "id_token_signing_alg_values_supported": ["RS256"],
        "claims_supported": ["sub", "iss", "aud", "exp", "iat"],
    }

    oidc_path = out_dir / "openid-configuration.json"
    oidc_path.write_text(json.dumps(oidc_config, indent=2))
    print(f"[+] {oidc_path}")

    print()
    print(f"[*] Issuer URL: {args.issuer}")
    print(f"[*] Key ID (kid): {kid}")
    print(f"[*] Done. Pliki gotowe do:")
    print(f"    1. terraform apply (uploadze keys/*.json do S3)")
    print(f"    2. Skopiuj sa-signer.key na K3s CP (/etc/rancher/k3s/keys/)")


if __name__ == "__main__":
    main()

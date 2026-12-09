import hashlib
import hmac
import secrets


def hash_senha(senha, salt=None):
    salt = salt or secrets.token_hex(16)
    h = hashlib.pbkdf2_hmac("sha256", senha.encode("utf-8"), bytes.fromhex(salt), 200_000).hex()
    return h, salt


def confere_senha(senha, h, salt):
    if not h or not salt:
        return False
    return hmac.compare_digest(hash_senha(senha, salt)[0], h)

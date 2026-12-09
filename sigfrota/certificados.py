"""Autoridade certificadora local (criada uma vez) e certificado do servidor.
As autoridades já existentes são reaproveitadas: ninguém precisa instalar ou parear de novo."""
import hashlib
import ipaddress
import json
from datetime import datetime, timedelta, timezone

# o certificado do navegador só vale para estas redes (não serve para outros sites)
REDES_PERMITIDAS = ["127.0.0.0/8", "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]


def _bibliotecas():
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import rsa
    from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID
    return x509, hashes, serialization, rsa, ExtendedKeyUsageOID, NameOID


def preparar_certificado(app, prefixo="", nome_autoridade="Autoridade Local - Frota Caldeira de Minas", restringir=True):
    """Devolve (certificado, chave) ou None."""
    try:
        x509, hashes, serialization, rsa, EKU, NameOID = _bibliotecas()
    except ImportError:
        return None
    try:
        d = app.cert_dir
        ca_crt, ca_key = d / f"{prefixo}ca.pem", d / f"{prefixo}ca-chave.pem"
        cert, chave, lista = d / f"{prefixo}cert.pem", d / f"{prefixo}chave.pem", d / f"{prefixo}ips.json"
        t0 = datetime.now(timezone.utc)
        redes = [ipaddress.ip_network(r) for r in REDES_PERMITIDAS]
        pem = serialization.Encoding.PEM

        if not (ca_crt.exists() and ca_key.exists()):
            cakey = rsa.generate_private_key(public_exponent=65537, key_size=2048)
            nome = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, nome_autoridade),
                              x509.NameAttribute(NameOID.ORGANIZATION_NAME, "Prefeitura Municipal de Caldeira de Minas")])
            b = (x509.CertificateBuilder().subject_name(nome).issuer_name(nome)
                 .public_key(cakey.public_key()).serial_number(x509.random_serial_number())
                 .not_valid_before(t0 - timedelta(days=1)).not_valid_after(t0 + timedelta(days=3650))
                 .add_extension(x509.BasicConstraints(ca=True, path_length=0), critical=True)
                 .add_extension(x509.KeyUsage(
                     digital_signature=False, content_commitment=False, key_encipherment=False,
                     data_encipherment=False, key_agreement=False, key_cert_sign=True,
                     crl_sign=True, encipher_only=False, decipher_only=False), critical=True)
                 .add_extension(x509.SubjectKeyIdentifier.from_public_key(cakey.public_key()), critical=False))
            if restringir:
                b = b.add_extension(x509.NameConstraints(
                    permitted_subtrees=[x509.DNSName("localhost")] + [x509.IPAddress(r) for r in redes],
                    excluded_subtrees=None), critical=True)
            ca = b.sign(cakey, hashes.SHA256())
            ca_key.write_bytes(cakey.private_bytes(
                pem, serialization.PrivateFormat.TraditionalOpenSSL, serialization.NoEncryption()))
            ca_crt.write_bytes(ca.public_bytes(pem))
            for f in (cert, chave, lista):  # certificado antigo deixa de valer
                f.unlink(missing_ok=True)

        ca_cert = x509.load_pem_x509_certificate(ca_crt.read_bytes())
        ca_priv = serialization.load_pem_private_key(ca_key.read_bytes(), password=None)
        ips = [i for i in sorted(set(app.ips_locais()) | {"127.0.0.1", "192.168.137.1"})
               if any(ipaddress.ip_address(i) in r for r in redes)]

        valido = False
        if cert.exists() and chave.exists() and lista.exists():
            try:
                info = json.loads(lista.read_text())
                atual = x509.load_pem_x509_certificate(cert.read_bytes())
                fim = getattr(atual, "not_valid_after_utc", None) or atual.not_valid_after.replace(tzinfo=timezone.utc)
                valido = isinstance(info, dict) and set(ips) <= set(info.get("ips", [])) and fim - t0 > timedelta(days=30)
            except Exception:  # noqa: BLE001
                valido = False
        if not valido:
            key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
            nome = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Levantamento da Frota - Caldeira de Minas")])
            san = [x509.DNSName("localhost")] + [x509.IPAddress(ipaddress.ip_address(i)) for i in ips]
            crt = (x509.CertificateBuilder().subject_name(nome).issuer_name(ca_cert.subject)
                   .public_key(key.public_key()).serial_number(x509.random_serial_number())
                   .not_valid_before(t0 - timedelta(days=1))
                   .not_valid_after(t0 + timedelta(days=800))  # iPhone exige no máximo 825 dias
                   .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
                   .add_extension(x509.KeyUsage(
                       digital_signature=True, content_commitment=False, key_encipherment=True,
                       data_encipherment=False, key_agreement=False, key_cert_sign=False,
                       crl_sign=False, encipher_only=False, decipher_only=False), critical=True)
                   .add_extension(x509.ExtendedKeyUsage([EKU.SERVER_AUTH]), critical=False)
                   .add_extension(x509.SubjectAlternativeName(san), critical=False)
                   .add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(ca_priv.public_key()),
                                  critical=False)
                   .sign(ca_priv, hashes.SHA256()))
            chave.write_bytes(key.private_bytes(
                pem, serialization.PrivateFormat.TraditionalOpenSSL, serialization.NoEncryption()))
            cert.write_bytes(crt.public_bytes(pem) + ca_cert.public_bytes(pem))
            lista.write_text(json.dumps({"ips": ips}))
        return cert, chave
    except Exception as e:  # noqa: BLE001
        app.log(f"  [!] Falha ao preparar o certificado: {e}")
        return None


def preparar_certificado_app(app):
    """Certificado exclusivo do aplicativo: a biblioteca TLS do Flutter não aceita autoridades com
    restrição por faixa de IP. Esta nunca é instalada em aparelho nenhum: só o app confia nela,
    depois de conferir a impressão digital lida no QR Code."""
    return preparar_certificado(app, "app-", "Autoridade do Aplicativo SIGFrota", False)


def digital_da_autoridade_app(app):
    """SHA-256 (hexadecimal) do certificado da autoridade do aplicativo, em DER."""
    from cryptography import x509
    from cryptography.hazmat.primitives import serialization
    ca = x509.load_pem_x509_certificate((app.cert_dir / "app-ca.pem").read_bytes())
    return hashlib.sha256(ca.public_bytes(serialization.Encoding.DER)).hexdigest()

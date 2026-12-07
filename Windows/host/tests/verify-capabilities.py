"""Exercise the packaged host CLI and real TLS in a disposable loopback environment."""
import datetime as dt
import hashlib
import json
import socket
import ssl
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import NameOID


def identity(root, name):
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    subject = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, name)])
    now = dt.datetime.now(dt.timezone.utc)
    cert = (x509.CertificateBuilder().subject_name(subject).issuer_name(subject)
            .public_key(key.public_key()).serial_number(x509.random_serial_number())
            .not_valid_before(now - dt.timedelta(minutes=5))
            .not_valid_after(now + dt.timedelta(days=1)).sign(key, hashes.SHA256()))
    crt, private = root / (name + ".crt"), root / (name + ".key")
    crt.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
    private.write_bytes(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                          serialization.NoEncryption()))
    return crt, private, cert.fingerprint(hashes.SHA256()).hex().upper()


def main(exe, root):
    server = identity(root, "QA-server")
    paired = identity(root, "QA-paired")
    other = identity(root, "QA-unknown")
    state = root / "state.json"
    grants = root / "permissions.json"

    def write_state(enabled=True, unique="QA-host-one"):
        tmp = state.with_suffix(".tmp")
        tmp.write_text(json.dumps({"root": {"uniqueid": unique, "named_devices": [
            {"name": "QA paired", "uuid": "local-qa-one", "cert": paired[0].read_text(),
             "enabled": enabled}]}}), encoding="utf8")
        tmp.replace(state)

    def cli(verb, *args):
        return subprocess.run([exe, verb, "--state", state, "--grants", grants, *args],
                              check=True, capture_output=True, timeout=10)

    write_state()
    with socket.socket() as reservation:
        reservation.bind(("127.0.0.1", 0))
        port = reservation.getsockname()[1]
    proc = subprocess.Popen([exe, "serve", "--state", state, "--grants", grants,
                             "--cert", server[0], "--key", server[1], "--bind", "127.0.0.1",
                             "--base-port", str(port - 32)], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            stdin=subprocess.PIPE, creationflags=subprocess.CREATE_NO_WINDOW)

    def request(client):
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.check_hostname = False
        ctx.load_verify_locations(cafile=str(server[0]))
        ctx.minimum_version = ctx.maximum_version = ssl.TLSVersion.TLSv1_2
        if client:
            ctx.load_cert_chain(str(client[0]), str(client[1]))
        with socket.create_connection(("127.0.0.1", port), timeout=5) as raw:
            with ctx.wrap_socket(raw, server_hostname="QA-server") as tls:
                assert hashlib.sha256(tls.getpeercert(True)).hexdigest().upper() == server[2]
                tls.sendall(b"LINKDESK/1 CAPABILITIES\n")
                with tls.makefile("rb") as reader:
                    line = reader.readline(65537)
                if not line:
                    raise ConnectionError("Peer closed connection")
                assert len(line) <= 65536 and line.endswith(b"\n")
                return json.loads(line)

    def denied(client):
        try:
            response = request(client)
        except (ConnectionError, ssl.SSLError):
            return
        assert response.get("error") == "not_authorized" and "status" not in response, list(response)

    try:
        until = time.monotonic() + 10
        while True:
            if proc.poll() is not None:
                raise RuntimeError("Host startup failed: " + proc.stderr.read(500).decode(errors="replace"))
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=0.2):
                    break
            except OSError:
                if time.monotonic() >= until: raise
                time.sleep(0.15)
        assert paired[2] in cli("devices").stdout.decode("utf8", errors="replace").upper()
        denied(None)
        denied(other)
        denied(paired)
        cli("grant", "--device", paired[2])
        reply = request(paired)
        assert reply["version"] == 1 and reply["capabilities"] == ["readStatus"]
        assert reply["status"]["schemaVersion"] == 1 and "displays" in reply["status"]
        denied(other)
        cli("revoke", "--device", paired[2])
        denied(paired)
        cli("grant", "--device", paired[2])
        write_state(False)
        denied(paired)
        write_state(True, "QA-host-two")
        denied(paired)
        print("PASS loopback TLS, explicit grant, live revocation, disabled pairing, host identity change")
    finally:
        proc.terminate()
        proc.communicate(timeout=10)


if __name__ == "__main__":
    executable = Path(sys.argv[1]) if len(sys.argv) == 2 else Path(__file__).resolve().parents[1]/"dist/LinkDeskHost.exe"
    with tempfile.TemporaryDirectory(prefix="linkdesk-host-qa-") as temp:
        main(executable.resolve(), Path(temp))

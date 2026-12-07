package com.limelight;

import com.limelight.nvstream.http.LimelightCryptoProvider;

import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.Principal;
import java.security.PrivateKey;
import java.security.cert.Certificate;
import java.security.cert.CertificateException;
import java.security.cert.X509Certificate;

import javax.net.ssl.KeyManager;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLHandshakeException;
import javax.net.ssl.SSLSocket;
import javax.net.ssl.TrustManager;
import javax.net.ssl.X509TrustManager;
import javax.net.ssl.X509KeyManager;

/** One fixed, read-only request. All trust and key material is scoped to this connection. */
final class LinkDeskHostStatusClient {
    private static final byte[] REQUEST = "LINKDESK/1 CAPABILITIES\n".getBytes(StandardCharsets.US_ASCII);
    private static final int MAX_RESPONSE_BYTES = 65536;

    static String query(Socket tcp, String host, int port, byte[] pairedDer,
                        LimelightCryptoProvider identity) throws IOException, GeneralSecurityException {
        if (pairedDer == null || pairedDer.length == 0) throw new CertificateException("Missing host pin");
        X509Certificate clientCertificate = identity.getClientCertificate();
        PrivateKey clientKey = identity.getClientPrivateKey();
        if (clientCertificate == null || clientKey == null) throw new CertificateException("Missing client identity");
        // A paired client has a self-signed certificate outside the host's public CA list.
        X509KeyManager client = new X509KeyManager() {
            public String chooseClientAlias(String[] types, Principal[] issuers, Socket socket) {
                for (String type : types) if (clientKey.getAlgorithm().equalsIgnoreCase(type)) return "paired";
                return null;
            }
            public String[] getClientAliases(String type, Principal[] issuers) {
                return clientKey.getAlgorithm().equalsIgnoreCase(type) ? new String[]{"paired"} : null;
            }
            public X509Certificate[] getCertificateChain(String alias) {
                return "paired".equals(alias) ? new X509Certificate[]{clientCertificate} : null;
            }
            public PrivateKey getPrivateKey(String alias) { return "paired".equals(alias) ? clientKey : null; }
            public String chooseServerAlias(String type, Principal[] issuers, Socket socket) { return null; }
            public String[] getServerAliases(String type, Principal[] issuers) { return null; }
        };
        X509TrustManager pin = new X509TrustManager() {
            public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
            public void checkClientTrusted(X509Certificate[] chain, String type) throws CertificateException {
                throw new CertificateException("Only host authentication is supported");
            }
            public void checkServerTrusted(X509Certificate[] chain, String type) throws CertificateException {
                if (chain == null || chain.length == 0 || !MessageDigest.isEqual(pairedDer, chain[0].getEncoded())) {
                    throw new CertificateException("Host certificate differs from pairing");
                }
                chain[0].checkValidity();
            }
        };
        SSLContext tls = SSLContext.getInstance("TLSv1.2");
        tls.init(new KeyManager[]{client}, new TrustManager[]{pin}, null);
        tcp.connect(new InetSocketAddress(host, port), 3000);
        tcp.setSoTimeout(10000);
        try (SSLSocket socket = (SSLSocket) tls.getSocketFactory().createSocket(tcp, host, port, true)) {
            socket.setEnabledProtocols(new String[]{"TLSv1.2"});
            socket.startHandshake();
            Certificate[] presented = socket.getSession().getLocalCertificates();
            if (presented == null || presented.length == 0 || !presented[0].equals(clientCertificate)) {
                throw new SSLHandshakeException("Host did not authenticate this client");
            }
            socket.getOutputStream().write(REQUEST);
            socket.getOutputStream().flush();
            return readLine(new BufferedInputStream(socket.getInputStream()));
        }
    }

    static String readLine(BufferedInputStream input) throws IOException {
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        for (int b; (b = input.read()) != -1;) {
            if (b == '\n') {
                return StandardCharsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes.toByteArray())).toString();
            }
            if (bytes.size() >= MAX_RESPONSE_BYTES) throw new IOException("Response exceeds limit");
            bytes.write(b);
        }
        throw new IOException("Incomplete response");
    }
}

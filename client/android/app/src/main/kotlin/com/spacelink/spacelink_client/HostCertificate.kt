package com.spacelink.spacelink_client

import android.content.Context
import android.util.Base64
import java.io.ByteArrayOutputStream
import java.io.File
import java.math.BigInteger
import java.security.KeyPairGenerator
import java.security.SecureRandom
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * The phone host's TLS certificate, as SpaceLink Host makes its own
 * (docs/PROTOCOL.md "Transport"): self-signed ECDSA P-256, subject
 * "CN=SpaceLink Host <hostId>", ten years. Android has no public API to build
 * a certificate, so the DER is written here. Kept in the app's private files;
 * clients pin it, so it changes only with the host identity.
 */
object HostCertificate {

    /** PEM certificate and PKCS#8 PEM key for [hostId], made on first use. */
    fun load(context: Context, hostId: String): Pair<String, String> {
        val certFile = File(context.filesDir, "host-cert.pem")
        val keyFile = File(context.filesDir, "host-key.pem")
        val idFile = File(context.filesDir, "host-cert.id")
        if (certFile.exists() && keyFile.exists() && idFile.exists() && idFile.readText() == hostId) {
            return certFile.readText() to keyFile.readText()
        }
        val (cert, key) = create(hostId)
        val certPem = pem("CERTIFICATE", cert)
        val keyPem = pem("PRIVATE KEY", key)
        keyFile.writeText(keyPem)
        certFile.writeText(certPem)
        idFile.writeText(hostId)
        return certPem to keyPem
    }

    private fun create(hostId: String): Pair<ByteArray, ByteArray> {
        val generator = KeyPairGenerator.getInstance("EC")
        generator.initialize(ECGenParameterSpec("secp256r1"), SecureRandom())
        val pair = generator.generateKeyPair()

        val ecdsaWithSha256 = seq(oid(byteArrayOf(0x2A, 0x86.toByte(), 0x48, 0xCE.toByte(), 0x3D, 0x04, 0x03, 0x02)))
        val name = seq(set(seq(oid(byteArrayOf(0x55, 0x04, 0x03)), tlv(0x0C, "SpaceLink Host $hostId".toByteArray()))))
        val now = System.currentTimeMillis()
        val notBefore = Date(now - 24L * 3600 * 1000)
        val notAfter = Date(now + 3650L * 24 * 3600 * 1000)
        val serial = BigInteger(1, ByteArray(16).also { SecureRandom().nextBytes(it) }.also { it[0] = (it[0].toInt() and 0x7F).toByte() })

        val tbs = seq(
            tlv(0xA0, integer(BigInteger.valueOf(2))), // version 3
            integer(serial),
            ecdsaWithSha256,
            name,
            seq(time(0x17, "yyMMddHHmmss'Z'", notBefore), time(0x18, "yyyyMMddHHmmss'Z'", notAfter)),
            name,
            pair.public.encoded, // SubjectPublicKeyInfo, already DER
        )
        val signature = Signature.getInstance("SHA256withECDSA").run {
            initSign(pair.private)
            update(tbs)
            sign()
        }
        val cert = seq(tbs, ecdsaWithSha256, tlv(0x03, byteArrayOf(0) + signature))
        return cert to pair.private.encoded // PKCS#8
    }

    private fun pem(label: String, der: ByteArray): String =
        "-----BEGIN $label-----\n" + Base64.encodeToString(der, Base64.NO_WRAP).chunked(64).joinToString("\n") + "\n-----END $label-----\n"

    private fun time(tag: Int, pattern: String, date: Date): ByteArray {
        val format = SimpleDateFormat(pattern, Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
        return tlv(tag, format.format(date).toByteArray())
    }

    private fun integer(value: BigInteger) = tlv(0x02, value.toByteArray())

    private fun oid(body: ByteArray) = tlv(0x06, body)

    private fun seq(vararg parts: ByteArray) = tlv(0x30, concat(parts))

    private fun set(vararg parts: ByteArray) = tlv(0x31, concat(parts))

    private fun concat(parts: Array<out ByteArray>): ByteArray {
        val out = ByteArrayOutputStream()
        parts.forEach { out.write(it) }
        return out.toByteArray()
    }

    private fun tlv(tag: Int, body: ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(tag)
        val length = body.size
        when {
            length < 0x80 -> out.write(length)
            length < 0x100 -> { out.write(0x81); out.write(length) }
            else -> { out.write(0x82); out.write(length shr 8); out.write(length and 0xFF) }
        }
        out.write(body)
        return out.toByteArray()
    }
}

package com.example.sottovuoto

import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.Ndef
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity(), NfcAdapter.ReaderCallback {
    private val nfc: NfcAdapter? by lazy { NfcAdapter.getDefaultAdapter(this) }
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sealed/nfc").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(
                    when (nfc?.isEnabled) {
                        null -> "unavailable"
                        true -> "ready"
                        false -> "disabled"
                    }
                )
                "read" -> {
                    finishRead(null)
                    pending = result
                    val flags = NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B or
                        NfcAdapter.FLAG_READER_NFC_F or NfcAdapter.FLAG_READER_NFC_V
                    nfc?.enableReaderMode(this, this, flags, null) ?: finishRead(null)
                }
                "cancel" -> {
                    finishRead(null)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onTagDiscovered(tag: Tag) {
        // Senza contenuto leggibile si usa l'identificativo del tag, che è fisso.
        val value = readText(tag) ?: ("NFC" + tag.id.joinToString("") { "%02X".format(it) })
        runOnUiThread { finishRead(value) }
    }

    private fun readText(tag: Tag): String? {
        val ndef = Ndef.get(tag) ?: return null
        val message: NdefMessage? = try {
            ndef.connect()
            ndef.ndefMessage
        } catch (_: Exception) {
            ndef.cachedNdefMessage
        } finally {
            try { ndef.close() } catch (_: Exception) {}
        }
        return message?.records?.firstNotNullOfOrNull { recordText(it) }
    }

    private fun recordText(record: NdefRecord): String? {
        record.toUri()?.let { return it.toString() }
        val isText = record.tnf == NdefRecord.TNF_WELL_KNOWN && record.type.contentEquals(NdefRecord.RTD_TEXT)
        if (!isText || record.payload.isEmpty()) return null
        val status = record.payload[0].toInt()
        val start = 1 + (status and 0x3F)
        if (start >= record.payload.size) return null
        val charset = if (status and 0x80 == 0) Charsets.UTF_8 else Charsets.UTF_16
        return String(record.payload, start, record.payload.size - start, charset).ifBlank { null }
    }

    private fun finishRead(value: String?) {
        val result = pending ?: return
        pending = null
        if (!isDestroyed) nfc?.disableReaderMode(this)
        result.success(value)
    }

    override fun onPause() {
        finishRead(null)
        super.onPause()
    }
}

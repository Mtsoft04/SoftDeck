package com.softmanh.softdeck

import android.graphics.BitmapFactory
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.util.concurrent.TimeUnit

private fun scanner() = BarcodeScanning.getClient(
    BarcodeScannerOptions.Builder().setBarcodeFormats(Barcode.FORMAT_QR_CODE).build(),
)

internal fun decodePairingQr(input: InputStream): String {
    val bytes = ByteArrayOutputStream().let { output ->
        val buffer = ByteArray(8192)
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            require(output.size() + count <= 12 * 1024 * 1024)
            output.write(buffer, 0, count)
        }
        output.toByteArray()
    }
    val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
    require(options.outWidth in 1..16_384 && options.outHeight in 1..16_384)
    val longest = maxOf(options.outWidth, options.outHeight)
    options.inSampleSize = (2 * Integer.highestOneBit((longest - 1) / 2048)).coerceAtLeast(1)
    options.inJustDecodeBounds = false
    val bitmap = requireNotNull(BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options))
    val reader = scanner()
    try {
        val found = Tasks.await(reader.process(InputImage.fromBitmap(bitmap, 0)), 8, TimeUnit.SECONDS)
        return found.mapNotNull(Barcode::getRawValue).single()
    } finally {
        reader.close()
        // ML Kit may still hold the bitmap when the wait is interrupted or times out.
    }
}

@androidx.annotation.OptIn(markerClass = [ExperimentalGetImage::class])
@Composable
internal fun PairingCamera(onDismiss: () -> Unit, onUnavailable: () -> Unit, onResult: (String) -> Unit) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current
    val view = remember(context) { PreviewView(context).apply { implementationMode = PreviewView.ImplementationMode.COMPATIBLE } }
    val result = rememberUpdatedState(onResult)
    val error = rememberUpdatedState(onUnavailable)

    DisposableEffect(view, lifecycle) {
        val main = ContextCompat.getMainExecutor(context)
        val future = ProcessCameraProvider.getInstance(context)
        val reader = scanner()
        val preview = Preview.Builder().build().apply { setSurfaceProvider(view.surfaceProvider) }
        val analysis = ImageAnalysis.Builder().setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
        var active = true
        var delivered = false
        analysis.setAnalyzer(main) { frame ->
            val image = frame.image
            if (!active || delivered || image == null) {
                frame.close()
            } else {
                try {
                    reader.process(InputImage.fromMediaImage(image, frame.imageInfo.rotationDegrees))
                        .addOnCompleteListener(main) { task ->
                            frame.close()
                            if (active && !delivered) {
                                if (!task.isSuccessful) {
                                    delivered = true
                                    error.value()
                                } else {
                                    val codes = task.result.mapNotNull(Barcode::getRawValue)
                                    codes.singleOrNull()?.let { raw ->
                                        delivered = true
                                        result.value(raw)
                                    }
                                }
                            }
                        }
                } catch (_: RuntimeException) {
                    frame.close()
                    if (active && !delivered) {
                        delivered = true
                        error.value()
                    }
                }
            }
        }
        future.addListener({
            if (active) {
                runCatching { future.get().bindToLifecycle(lifecycle, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis) }
                    .onFailure { error.value() }
            }
        }, main)
        onDispose {
            active = false
            analysis.clearAnalyzer()
            if (future.isDone) runCatching { future.get().unbind(preview, analysis) }
            reader.close()
        }
    }

    AlertDialog(onDismissRequest = onDismiss, title = { Text(stringResource(R.string.scan_qr)) },
        text = { AndroidView(factory = { view }, modifier = Modifier.fillMaxWidth().height(300.dp)) },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

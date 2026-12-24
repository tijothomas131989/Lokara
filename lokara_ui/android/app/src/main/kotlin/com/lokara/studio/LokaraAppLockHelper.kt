package com.lokara.studio

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import io.flutter.plugin.common.MethodChannel

/**
 * Native Android App Lock using built-in BiometricPrompt (API 28+) and
 * KeyguardManager device-credential fallback (zero third-party dependency bloat).
 */
class LokaraAppLockHelper(private val activity: Activity) {
    companion object {
        const val REQ_DEVICE_CREDENTIAL = 4920
    }

    private var pendingCredentialResult: MethodChannel.Result? = null
    private var activeCancellation: CancellationSignal? = null

    fun canUseAppLock(): Map<String, Any> {
        val km = activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val hasSecureLock = km.isDeviceSecure
        var hasBiometric = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bm = activity.getSystemService(BiometricManager::class.java)
            if (bm != null) {
                val res = bm.canAuthenticate(
                    BiometricManager.Authenticators.BIOMETRIC_STRONG or
                        BiometricManager.Authenticators.BIOMETRIC_WEAK
                )
                hasBiometric = res == BiometricManager.BIOMETRIC_SUCCESS
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val bm = activity.getSystemService(BiometricManager::class.java)
            if (bm != null) {
                @Suppress("DEPRECATION")
                hasBiometric = bm.canAuthenticate() == BiometricManager.BIOMETRIC_SUCCESS
            }
        }
        return mapOf(
            "supported" to (hasSecureLock || hasBiometric),
            "hasBiometric" to hasBiometric,
            "hasDeviceCredential" to hasSecureLock,
            "reason" to when {
                hasBiometric && hasSecureLock -> "Biometric and device PIN/pattern available"
                hasBiometric -> "Biometric unlock available"
                hasSecureLock -> "Device PIN, pattern, or password available"
                else -> "No screen lock or biometric enrolled in Android Settings."
            }
        )
    }

    fun authenticate(title: String, subtitle: String, result: MethodChannel.Result) {
        val status = canUseAppLock()
        if (status["supported"] != true) {
            result.success(
                mapOf(
                    "ok" to false,
                    "error" to (status["reason"] ?: "No biometric or device lock enrolled.")
                )
            )
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                activeCancellation?.cancel()
                val cancellation = CancellationSignal()
                activeCancellation = cancellation
                var replied = false

                val prompt = BiometricPrompt.Builder(activity)
                    .setTitle(title)
                    .setSubtitle(subtitle)
                    .setAllowedAuthenticators(
                        BiometricManager.Authenticators.BIOMETRIC_STRONG or
                            BiometricManager.Authenticators.BIOMETRIC_WEAK or
                            BiometricManager.Authenticators.DEVICE_CREDENTIAL
                    )
                    .build()

                prompt.authenticate(
                    cancellation,
                    activity.mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult?) {
                            if (replied) return
                            replied = true
                            activeCancellation = null
                            result.success(mapOf("ok" to true))
                        }

                        override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                            if (replied) return
                            replied = true
                            activeCancellation = null
                            result.success(
                                mapOf(
                                    "ok" to false,
                                    "error" to (errString?.toString() ?: "Authentication cancelled")
                                )
                            )
                        }

                        override fun onAuthenticationFailed() {
                            // Keep prompt open for retry
                        }
                    }
                )
                return
            } catch (_: Throwable) {
                // Fall through to KeyguardManager credential intent
            }
        }

        launchDeviceCredentialFallback(title, subtitle, result)
    }

    private fun launchDeviceCredentialFallback(
        title: String,
        subtitle: String,
        result: MethodChannel.Result
    ) {
        val km = activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        @Suppress("DEPRECATION")
        val intent = km.createConfirmDeviceCredentialIntent(title, subtitle)
        if (intent == null) {
            result.success(
                mapOf(
                    "ok" to false,
                    "error" to "No screen lock configured on this device."
                )
            )
            return
        }
        pendingCredentialResult = result
        @Suppress("DEPRECATION")
        activity.startActivityForResult(intent, REQ_DEVICE_CREDENTIAL)
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQ_DEVICE_CREDENTIAL) return false
        val res = pendingCredentialResult ?: return true
        pendingCredentialResult = null
        if (resultCode == Activity.RESULT_OK) {
            res.success(mapOf("ok" to true))
        } else {
            res.success(mapOf("ok" to false, "error" to "Unlock cancelled."))
        }
        return true
    }
}

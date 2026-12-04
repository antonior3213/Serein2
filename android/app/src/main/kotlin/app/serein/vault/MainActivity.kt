package app.serein.vault

import android.app.KeyguardManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.view.WindowManager
import android.view.Gravity
import android.view.autofill.AutofillId
import android.view.autofill.AutofillValue
import android.view.autofill.AutofillManager
import android.service.autofill.Dataset
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.security.MessageDigest
import java.security.KeyStore
import java.security.DigestInputStream
import java.io.InputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class AutofillActivity : MainActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val metrics = resources.displayMetrics
        window.setGravity(Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
        window.setLayout(
            minOf(metrics.widthPixels, (480 * metrics.density).toInt()),
            (metrics.heightPixels * 0.65f).toInt()
        )
    }
}

open class MainActivity : FlutterFragmentActivity() {
    companion object {
        private val documentIO = Executors.newSingleThreadExecutor()
    }
    private val channelName = "serein/file_dialogs"
    private val securityChannelName = "serein/security"
    private val preferencesName = "serein_selected_documents"
    private val biometricPreferencesName = "serein_biometric_unlock"
    private val biometricCredentialKey = "encrypted_credential"
    private val biometricKeyAlias = "serein_biometric_unlock_key"
    private var pendingResult: MethodChannel.Result? = null
    private var pendingAction: String? = null
    private var recoveryPath: String? = null
    private var autofillChannel: MethodChannel? = null
    private var pendingAutofill: AutofillRequest? = null
    private val openRequestCode = 41_001
    private val saveRequestCode = 41_002
    private val autofillSettingsRequestCode = 41_003
    private val recoveryRequestCode = 41_004
    private var pendingAutofillSettingsResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        pendingAutofill = autofillRequest(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val request = autofillRequest(intent)
        if (request != null) {
            pendingAutofill = request
            autofillChannel?.invokeMethod("requestAvailable", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openVault" -> launchPicker("openVault", result)
                    "saveVault" -> launchPicker("saveVault", result,
                        call.argument<String>("suggestedName") ?: "mi-boveda.kdbx")
                    "prepareVault" -> runSafOperation(result) {
                        prepareVault(requireNotNull(call.argument<String>("path")))
                    }
                    "rememberOpened" -> {
                        val path = requireNotNull(call.argument<String>("path"))
                        getSharedPreferences(preferencesName, MODE_PRIVATE).edit()
                            .putString("last_vault_path", path).apply()
                        result.success(null)
                    }
                    "saveRecoveryCopy" -> {
                        if (pendingResult == null) recoveryPath = call.argument<String>("path")
                        launchPicker("saveRecoveryCopy", result, "boveda-recuperada.kdbx")
                    }
                    "commitVaultFile" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("BAD_PATH", "No se pudo acceder al archivo.", null)
                        } else {
                            runSafOperation(result) { commitPrivateCopy(path) }
                        }
                    }
                    "externalVaultMatches" -> {
                        val path = call.argument<String>("path")
                        val digest = call.argument<String>("digest")
                        if (path == null || digest == null) {
                            result.success(false)
                        } else {
                            runSafOperation(result) {
                                hashSelectedDocument(path) == digest
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, securityChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isBiometricAvailable" -> result.success(isBiometricAvailable())
                    "hasBiometricUnlock" -> result.success(hasBiometricUnlock())
                    "enableBiometricUnlock" -> {
                        val password = call.argument<String>("masterPassword")
                        val path = call.argument<String>("vaultPath")
                        if (password.isNullOrEmpty() || path.isNullOrEmpty()) {
                            result.error("BAD_REQUEST", "No se pudo configurar la huella.", null)
                        } else {
                            enableBiometricUnlock(password, path, result)
                        }
                    }
                    "unlockWithBiometric" -> unlockWithBiometric(result)
                    "disableBiometricUnlock" -> disableBiometricUnlock(result)
                    else -> result.notImplemented()
                }
            }

        autofillChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "serein/autofill"
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPendingRequest" -> result.success(pendingAutofill?.asMap())
                    "getAutofillStatus" -> result.success(autofillStatus())
                    "openSettings" -> {
                        val status = autofillStatus()
                        if (status["supported"] != true) {
                            result.error(
                                "AUTOFILL_UNSUPPORTED",
                                "Este dispositivo no permite servicios de autocompletado.",
                                null
                            )
                        } else if (status["enabled"] == true) {
                            result.success(true)
                        } else if (pendingAutofillSettingsResult != null) {
                            result.error(
                                "AUTOFILL_SETTINGS_BUSY",
                                "Los ajustes de autocompletado ya están abiertos.",
                                null
                            )
                        } else {
                            try {
                                pendingAutofillSettingsResult = result
                                startActivityForResult(
                                    Intent(android.provider.Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE).apply {
                                        data = Uri.parse("package:$packageName")
                                    },
                                    autofillSettingsRequestCode
                                )
                            } catch (_: Exception) {
                                pendingAutofillSettingsResult = null
                                result.error(
                                    "AUTOFILL_SETTINGS_UNAVAILABLE",
                                    "No se pudieron abrir los ajustes de autocompletado.",
                                    null
                                )
                            }
                        }
                    }
                    "complete" -> {
                        val username = call.argument<String>("username")
                        val password = call.argument<String>("password")
                        completeAutofill(username, password, result)
                    }
                    "cancel" -> {
                        cancelAutofill()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serein/preferences")
            .setMethodCallHandler { call, result ->
                val preferences = getSharedPreferences("serein_app_preferences", MODE_PRIVATE)
                when (call.method) {
                    "loadCustomization" -> result.success(
                        preferences.getString("customization", null)
                    )
                    "saveCustomization" -> {
                        val encoded = call.arguments as? String
                        if (encoded == null) {
                            result.error(
                                "INVALID_CUSTOMIZATION",
                                "No se pudieron guardar los ajustes visuales.",
                                null
                            )
                        } else {
                            result.success(
                                preferences.edit().putString("customization", encoded).commit()
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun autofillRequest(source: Intent?): AutofillRequest? {
        if (this !is AutofillActivity ||
            source?.getBooleanExtra(SereinAutofillService.EXTRA_AUTOFILL_REQUEST, false) != true) {
            return null
        }
        return AutofillRequest(
            targetPackage = source.getStringExtra(SereinAutofillService.EXTRA_TARGET_PACKAGE).orEmpty(),
            targetDomain = source.getStringExtra(SereinAutofillService.EXTRA_TARGET_DOMAIN).orEmpty(),
            usernameId = parcelableAutofillId(source, SereinAutofillService.EXTRA_USERNAME_ID),
            passwordId = parcelableAutofillId(source, SereinAutofillService.EXTRA_PASSWORD_ID),
            lastVaultPath = getSharedPreferences(preferencesName, MODE_PRIVATE)
                .getString("last_vault_path", null)
        )
    }

    @Suppress("DEPRECATION")
    private fun parcelableAutofillId(source: Intent, key: String): AutofillId? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            source.getParcelableExtra(key, AutofillId::class.java)
        } else {
            source.getParcelableExtra(key)
        }

    private fun completeAutofill(
        username: String?,
        password: String?,
        result: MethodChannel.Result
    ) {
        val request = pendingAutofill
        if (request == null || request.passwordId == null && request.usernameId == null) {
            result.error("NO_AUTOFILL_REQUEST", "No hay una solicitud de autocompletado activa.", null)
            return
        }
        if ((request.passwordId == null || password == null) &&
            (request.usernameId == null || username == null)) {
            result.error("MISSING_AUTOFILL_VALUE", "Falta un dato para completar el formulario.", null)
            return
        }
        try {
            val dataset = Dataset.Builder(SereinAutofillService.presentation(this))
            if (username != null) request.usernameId?.let {
                dataset.setValue(it, AutofillValue.forText(username))
            }
            if (password != null) request.passwordId?.let {
                dataset.setValue(it, AutofillValue.forText(password))
            }
            val reply = Intent().putExtra(
                AutofillManager.EXTRA_AUTHENTICATION_RESULT,
                dataset.build()
            )
            setResult(RESULT_OK, reply)
            pendingAutofill = null
            result.success(true)
            finish()
        } catch (_: Exception) {
            result.error("AUTOFILL_FAILED", "No se pudo completar el formulario.", null)
        }
    }

    private fun cancelAutofill() {
        if (pendingAutofill == null) return
        setResult(RESULT_CANCELED, Intent().putExtras(Bundle.EMPTY))
        pendingAutofill = null
        finish()
    }

    private data class AutofillRequest(
        val targetPackage: String,
        val targetDomain: String,
        val usernameId: AutofillId?,
        val passwordId: AutofillId?,
        val lastVaultPath: String?
    ) {
        fun asMap(): Map<String, Any?> = mapOf(
            "targetPackage" to targetPackage,
            "targetDomain" to targetDomain,
            "hasUsernameField" to (usernameId != null),
            "hasPasswordField" to (passwordId != null),
            "lastVaultPath" to lastVaultPath
        )
    }

    private fun isBiometricAvailable(): Boolean {
        val keyguard = getSystemService(KEYGUARD_SERVICE) as KeyguardManager
        val biometricStatus = BiometricManager.from(this).canAuthenticate(
            BiometricManager.Authenticators.BIOMETRIC_STRONG
        )
        return keyguard.isDeviceSecure &&
            biometricStatus == BiometricManager.BIOMETRIC_SUCCESS
    }

    private fun biometricPreferences() =
        getSharedPreferences(biometricPreferencesName, MODE_PRIVATE)

    private fun hasBiometricUnlock(): Boolean =
        biometricPreferences().contains(biometricCredentialKey)

    private fun biometricKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(biometricKeyAlias, null) as? SecretKey)?.let { return it }

        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore"
        )
        val builder = KeyGenParameterSpec.Builder(
            biometricKeyAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            builder.setUserAuthenticationParameters(
                0,
                KeyProperties.AUTH_BIOMETRIC_STRONG
            )
        } else {
            @Suppress("DEPRECATION")
            builder.setUserAuthenticationValidityDurationSeconds(-1)
        }

        generator.init(builder.build())
        return generator.generateKey()
    }

    private fun biometricPromptInfo(title: String, subtitle: String) =
        BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(subtitle)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .setNegativeButtonText("Cancelar")
            .build()

    private fun runBiometricCipher(
        cipher: Cipher,
        title: String,
        subtitle: String,
        result: MethodChannel.Result,
        onAuthenticated: (Cipher) -> Unit,
        onError: () -> Unit = {}
    ) {
        val prompt = BiometricPrompt(
            this,
            ContextCompat.getMainExecutor(this),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    authResult: BiometricPrompt.AuthenticationResult
                ) {
                    val authorizedCipher = authResult.cryptoObject?.cipher
                    if (authorizedCipher == null) {
                        onError()
                        result.error(
                            "BIOMETRIC_OPERATION_FAILED",
                            "No se pudo completar la operación biométrica.",
                            null
                        )
                    } else {
                        try {
                            onAuthenticated(authorizedCipher)
                        } catch (_: Exception) {
                            onError()
                            result.error(
                                "BIOMETRIC_OPERATION_FAILED",
                                "No se pudo completar la operación biométrica.",
                                null
                            )
                        }
                    }
                }

                override fun onAuthenticationError(
                    errorCode: Int,
                    errString: CharSequence
                ) {
                    onError()
                    result.error(
                        "BIOMETRIC_CANCELLED",
                        "No se completó la autenticación biométrica.",
                        null
                    )
                }
            }
        )
        prompt.authenticate(biometricPromptInfo(title, subtitle), BiometricPrompt.CryptoObject(cipher))
    }

    private fun enableBiometricUnlock(
        masterPassword: String,
        vaultPath: String,
        result: MethodChannel.Result
    ) {
        if (!isBiometricAvailable()) {
            result.error("BIOMETRIC_UNAVAILABLE", "La huella no está disponible.", null)
            return
        }

        try {
            val file = File(vaultPath).canonicalFile
            selectedDocument(file.path)
            if (!file.isFile) throw IllegalStateException("Bóveda no disponible.")

            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, biometricKey())
            runBiometricCipher(
                cipher,
                "Activar desbloqueo con huella",
                "Autoriza guardar el acceso protegido en este dispositivo.",
                result,
                onAuthenticated = { authorizedCipher ->
                    val plainText = JSONObject()
                        .put("masterPassword", masterPassword)
                        .put("vaultPath", file.path)
                        .toString()
                        .toByteArray(Charsets.UTF_8)
                    val encrypted = try {
                        authorizedCipher.doFinal(plainText)
                    } finally {
                        plainText.fill(0)
                    }
                    val payload = JSONObject()
                        .put("iv", Base64.encodeToString(authorizedCipher.iv, Base64.NO_WRAP))
                        .put("ciphertext", Base64.encodeToString(encrypted, Base64.NO_WRAP))
                        .toString()
                    val saved = biometricPreferences().edit()
                        .putString(biometricCredentialKey, payload)
                        .commit()
                    if (!saved) throw IllegalStateException("No se pudo guardar el acceso.")
                    result.success(true)
                },
                onError = {
                    if (!hasBiometricUnlock()) deleteBiometricKey()
                }
            )
        } catch (_: Exception) {
            if (!hasBiometricUnlock()) deleteBiometricKey()
            result.error(
                "BIOMETRIC_SETUP_FAILED",
                "No se pudo activar el desbloqueo con huella.",
                null
            )
        }
    }

    private fun unlockWithBiometric(result: MethodChannel.Result) {
        if (!hasBiometricUnlock()) {
            result.error("NO_BIOMETRIC_UNLOCK", "No hay un acceso con huella configurado.", null)
            return
        }

        try {
            val payload = biometricPreferences()
                .getString(biometricCredentialKey, null)
                ?: throw IllegalStateException("No hay acceso configurado.")
            val stored = JSONObject(payload)
            val iv = Base64.decode(stored.getString("iv"), Base64.NO_WRAP)
            val encrypted = Base64.decode(stored.getString("ciphertext"), Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, biometricKey(), GCMParameterSpec(128, iv))
            runBiometricCipher(
                cipher,
                "Desbloquear Serein",
                "Confirma tu identidad para abrir la bóveda.",
                result,
                onAuthenticated = { authorizedCipher ->
                    val plainText = authorizedCipher.doFinal(encrypted)
                    try {
                        val credential = JSONObject(String(plainText, Charsets.UTF_8))
                        val password = credential.getString("masterPassword")
                        val path = File(credential.getString("vaultPath")).canonicalPath
                        selectedDocument(path)
                        if (!File(path).isFile) {
                            throw IllegalStateException("Bóveda no disponible.")
                        }
                        result.success(mapOf("masterPassword" to password, "vaultPath" to path))
                    } finally {
                        plainText.fill(0)
                    }
                }
            )
        } catch (_: Exception) {
            result.error(
                "BIOMETRIC_UNLOCK_FAILED",
                "No se pudo desbloquear con huella. Usa la contraseña maestra.",
                null
            )
        }
    }

    private fun disableBiometricUnlock(result: MethodChannel.Result) {
        try {
            val saved = biometricPreferences().edit()
                .remove(biometricCredentialKey)
                .commit()
            deleteBiometricKey()
            if (!saved) throw IllegalStateException("No se pudo borrar el acceso.")
            result.success(true)
        } catch (_: Exception) {
            result.error(
                "BIOMETRIC_DISABLE_FAILED",
                "No se pudo desactivar el desbloqueo con huella.",
                null
            )
        }
    }

    private fun deleteBiometricKey() {
        try {
            val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            if (keyStore.containsAlias(biometricKeyAlias)) {
                keyStore.deleteEntry(biometricKeyAlias)
            }
        } catch (_: Exception) {
            // A stale key cannot unlock anything after the encrypted credential is removed.
        }
    }

    private fun launchPicker(
        action: String,
        result: MethodChannel.Result,
        suggestedName: String = "mi-boveda.kdbx"
    ) {
        if (pendingResult != null) {
            result.error("PICKER_BUSY", "Ya hay un selector abierto.", null)
            return
        }
        pendingResult = result
        pendingAction = action
        val intent = if (action == "openVault") {
            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf("application/octet-stream", "application/x-keepass2")
                )
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            }
        } else {
            Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/octet-stream"
                putExtra(Intent.EXTRA_TITLE, suggestedName)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            }
        }
        try {
            startActivityForResult(
                intent,
                when (action) {
                    "openVault" -> openRequestCode
                    "saveRecoveryCopy" -> recoveryRequestCode
                    else -> saveRequestCode
                }
            )
        } catch (_: Exception) {
            pendingResult = null
            pendingAction = null
            result.error("PICKER_UNAVAILABLE", "No se pudo abrir el selector de archivos.", null)
        }
    }

    @Deprecated("FlutterActivity is an Activity rather than ComponentActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == autofillSettingsRequestCode) {
            val result = pendingAutofillSettingsResult
            pendingAutofillSettingsResult = null
            result?.success(resultCode == RESULT_OK && autofillStatus()["enabled"] == true)
            return
        }
        val action = when (requestCode) {
            openRequestCode -> "openVault"
            saveRequestCode -> "saveVault"
            recoveryRequestCode -> "saveRecoveryCopy"
            else -> return
        }
        finishSelection(resultCode, data, action)
    }

    private fun finishSelection(resultCode: Int, data: Intent?, action: String) {
        val result = pendingResult ?: return
        if (pendingAction != action) return
        pendingResult = null
        pendingAction = null
        val recovery = recoveryPath
        recoveryPath = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }

        runSafOperation(result) {
            rememberDocumentPermission(uri, data.flags)
            if (action == "saveRecoveryCopy") {
                val (file, originalUri) = selectedDocument(requireNotNull(recovery))
                require(uri != originalUri && documentDigest(uri) == emptyDigest())
                val digest = file.inputStream().use(::digest)
                writeDocument(file, uri, digest)
                setBaseline(file, digest)
                true
            } else {
                val privateFile = privateVaultFile(uri)
                if (action == "saveVault") {
                    require(!privateFile.exists() && documentDigest(uri) == emptyDigest())
                    setBaseline(privateFile, emptyDigest())
                }
                rememberDocument(privateFile, uri)
                privateFile.absolutePath
            }
        }
    }

    private fun rememberDocumentPermission(uri: Uri, grantedFlags: Int) {
        val permissions = grantedFlags and
            (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        if (permissions != 0) {
            contentResolver.takePersistableUriPermission(uri, permissions)
        }
    }

    private fun vaultDirectory(): File = File(filesDir, "vaults").apply {
        if (!exists() && !mkdirs()) throw IllegalStateException("No se pudo preparar el espacio privado.")
    }

    private fun privateVaultFile(uri: Uri): File {
        val prefs = getSharedPreferences(preferencesName, MODE_PRIVATE)
        // Keep paths stored in biometric credentials from older installations valid.
        val previous = prefs.getString("working:$uri", null) ?: prefs.getString("last_vault_path", null)
        if (previous != null && prefs.getString(previous, null) == uri.toString()) {
            return selectedDocument(previous).first
        }
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(uri.toString().toByteArray(Charsets.UTF_8))
            .joinToString("") { byte -> "%02x".format(byte.toInt() and 0xff) }
            .take(24)
        return File(vaultDirectory(), "vault-$digest.kdbx")
    }

    private fun prepareVault(path: String): Boolean {
        val (file, uri) = selectedDocument(path)
        val baseline = getSharedPreferences(preferencesName, MODE_PRIVATE)
            .getString("base:${file.canonicalPath}", null)
        val local = if (file.isFile) file.inputStream().use(::digest) else null
        val pending = local != null && baseline != null && local != baseline
        val temp = File.createTempFile("import-", ".tmp", vaultDirectory())
        try {
            val hash = MessageDigest.getInstance("SHA-256")
            try {
                DigestInputStream(requireNotNull(contentResolver.openInputStream(uri)), hash).use { source ->
                    FileOutputStream(temp).use { target -> source.copyTo(target); target.fd.sync() }
                }
            } catch (error: Exception) {
                if (pending) return true
                throw error
            }
            val external = hex(hash.digest())
            if (pending && local != external) return true
            if (local != external) {
                if (local != null && baseline == null) {
                    // The old cache format did not record whether an export had failed.
                    file.copyTo(File("${file.path}.backup-${System.currentTimeMillis() * 1000}.kdbx"))
                }
                Files.move(temp.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING)
            }
            setBaseline(file, external)
            return false
        } finally {
            temp.delete()
        }
    }

    private fun rememberDocument(file: File, uri: Uri) {
        getSharedPreferences(preferencesName, MODE_PRIVATE)
            .edit()
            .putString(file.canonicalPath, uri.toString())
            .putString("working:$uri", file.canonicalPath)
            .apply()
    }

    private fun autofillStatus(): Map<String, Boolean> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return mapOf("supported" to false, "enabled" to false)
        }
        val manager = getSystemService(AutofillManager::class.java)
            ?: return mapOf("supported" to false, "enabled" to false)
        return mapOf(
            "supported" to manager.isAutofillSupported,
            "enabled" to isSereinAutofillEnabled(manager)
        )
    }

    private fun isSereinAutofillEnabled(manager: AutofillManager): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val component = manager.autofillServiceComponentName ?: return false
            return component.packageName == packageName &&
                component.className == "$packageName.SereinAutofillService"
        }
        return manager.hasEnabledAutofillServices()
    }

    private fun selectedDocument(path: String): Pair<File, Uri> {
        val directory = vaultDirectory().canonicalFile
        val file = File(path).canonicalFile
        if (!file.path.startsWith(directory.path + File.separator)) {
            throw SecurityException("Ruta no válida.")
        }
        val uriString = getSharedPreferences(preferencesName, MODE_PRIVATE)
            .getString(file.path, null)
            ?: throw IllegalStateException("No hay acceso al archivo elegido.")
        return Pair(file, Uri.parse(uriString))
    }

    private fun commitPrivateCopy(path: String): Boolean {
        val (file, uri) = selectedDocument(path)
        val baseline = getSharedPreferences(preferencesName, MODE_PRIVATE)
            .getString("base:${file.canonicalPath}", null) ?: throw IllegalStateException()
        val current = documentDigest(uri)
        val local = file.inputStream().use(::digest)
        if (current != local) {
            check(current == baseline)
            writeDocument(file, uri, local)
        }
        setBaseline(file, local)
        return true
    }

    private fun setBaseline(file: File, value: String) {
        check(getSharedPreferences(preferencesName, MODE_PRIVATE).edit()
            .putString("base:${file.canonicalPath}", value).commit())
    }

    private fun writeDocument(file: File, uri: Uri, expected: String) {
        val output = contentResolver.openOutputStream(uri, "wt")
            ?: throw IllegalStateException("No se pudo guardar el archivo elegido.")
        output.use { destination ->
            FileInputStream(file).use { source -> source.copyTo(destination) }
        }
        check(documentDigest(uri) == expected)
    }

    private fun hashSelectedDocument(path: String): String {
        val (_, uri) = selectedDocument(path)
        return documentDigest(uri)
    }

    private fun documentDigest(uri: Uri) =
        requireNotNull(contentResolver.openInputStream(uri)).use(::digest)

    private fun emptyDigest() = hex(MessageDigest.getInstance("SHA-256").digest())

    private fun digest(input: InputStream): String {
        val hash = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(64 * 1024)
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            hash.update(buffer, 0, count)
        }
        return hex(hash.digest())
    }

    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it.toInt() and 0xff) }

    private fun runSafOperation(result: MethodChannel.Result, operation: () -> Any) {
        documentIO.execute {
            try {
                val value = operation()
                runOnUiThread { result.success(value) }
            } catch (_: Exception) {
                runOnUiThread { result.error("VAULT_FILE_UNAVAILABLE", "No se pudo acceder al documento.", null) }
            }
        }
    }
}

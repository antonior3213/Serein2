package app.serein.vault

import android.app.PendingIntent
import android.app.assist.AssistStructure
import android.content.Intent
import android.os.CancellationSignal
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.text.InputType
import android.view.View
import android.view.autofill.AutofillId
import android.widget.RemoteViews

class SereinAutofillService : AutofillService() {
    override fun onFillRequest(
        request: FillRequest,
        cancellationSignal: CancellationSignal,
        callback: FillCallback
    ) {
        if (cancellationSignal.isCanceled) {
            callback.onSuccess(null)
            return
        }

        val structure = request.fillContexts.lastOrNull()?.structure
        if (structure == null) {
            callback.onSuccess(null)
            return
        }

        val packageName = structure.activityComponent?.packageName.orEmpty()
        if (packageName.isBlank() || packageName == applicationContext.packageName) {
            callback.onSuccess(null)
            return
        }

        val fields = mutableListOf<FieldCandidate>()
        collectFields(structure, fields)
        val password = fields.firstOrNull { it.kind == FieldKind.PASSWORD }
        val username = fields.firstOrNull { it.kind == FieldKind.USERNAME }
        if (password == null && username == null) {
            callback.onSuccess(null)
            return
        }

        val domain = fields.firstNotNullOfOrNull { it.webDomain }
        val launch = Intent(this, MainActivity::class.java).apply {
            putExtra(EXTRA_AUTOFILL_REQUEST, true)
            putExtra(EXTRA_TARGET_PACKAGE, packageName)
            putExtra(EXTRA_TARGET_DOMAIN, domain.orEmpty())
            password?.id?.let { putExtra(EXTRA_PASSWORD_ID, it) }
            username?.id?.let { putExtra(EXTRA_USERNAME_ID, it) }
            putExtras(android.os.Bundle.EMPTY)
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        val authentication = PendingIntent.getActivity(
            this,
            System.nanoTime().toInt(),
            launch,
            flags
        )

        val presentation = RemoteViews(this.packageName, android.R.layout.simple_list_item_1)
        presentation.setTextViewText(android.R.id.text1, "Desbloquear Serein")
        val lockedDataset = Dataset.Builder(presentation)
            .setAuthentication(authentication.intentSender)
            .build()

        callback.onSuccess(
            FillResponse.Builder()
                .addDataset(lockedDataset)
                .build()
        )
    }

    override fun onSaveRequest(
        request: android.service.autofill.SaveRequest,
        callback: android.service.autofill.SaveCallback
    ) {
        // Serein does not persist form values automatically. The user creates or
        // edits an entry inside the unlocked vault instead.
        callback.onSuccess()
    }

    private fun collectFields(
        structure: AssistStructure,
        fields: MutableList<FieldCandidate>
    ) {
        for (windowIndex in 0 until structure.windowNodeCount) {
            visit(structure.getWindowNodeAt(windowIndex).rootViewNode, fields)
        }
    }

    private fun visit(node: AssistStructure.ViewNode, fields: MutableList<FieldCandidate>) {
        val id = node.autofillId
        val type = classify(node)
        if (id != null && type != null && node.autofillType == View.AUTOFILL_TYPE_TEXT) {
            fields.add(FieldCandidate(id, type, node.webDomain))
        }
        for (index in 0 until node.childCount) visit(node.getChildAt(index), fields)
    }

    private fun classify(node: AssistStructure.ViewNode): FieldKind? {
        val hints = node.autofillHints.orEmpty().toSet()
        if (hints.any { it in PASSWORD_HINTS }) return FieldKind.PASSWORD
        if (hints.any { it in USERNAME_HINTS }) return FieldKind.USERNAME

        val inputType = node.inputType
        val inputClass = inputType and InputType.TYPE_MASK_CLASS
        val variation = inputType and InputType.TYPE_MASK_VARIATION
        return when {
            inputClass == InputType.TYPE_CLASS_TEXT && variation in TEXT_PASSWORD_VARIATIONS ->
                FieldKind.PASSWORD
            inputClass == InputType.TYPE_CLASS_NUMBER &&
                variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD -> FieldKind.PASSWORD
            inputClass == InputType.TYPE_CLASS_TEXT && variation in USERNAME_VARIATIONS ->
                FieldKind.USERNAME
            else -> null
        }
    }

    private data class FieldCandidate(
        val id: AutofillId,
        val kind: FieldKind,
        val webDomain: String?
    )

    private enum class FieldKind { USERNAME, PASSWORD }

    companion object {
        const val EXTRA_AUTOFILL_REQUEST = "serein.autofill.request"
        const val EXTRA_TARGET_PACKAGE = "serein.autofill.package"
        const val EXTRA_TARGET_DOMAIN = "serein.autofill.domain"
        const val EXTRA_USERNAME_ID = "serein.autofill.username_id"
        const val EXTRA_PASSWORD_ID = "serein.autofill.password_id"
        private val PASSWORD_HINTS = setOf(
            View.AUTOFILL_HINT_PASSWORD,
            "newPassword"
        )
        private val USERNAME_HINTS = setOf(
            View.AUTOFILL_HINT_USERNAME,
            View.AUTOFILL_HINT_EMAIL_ADDRESS
        )
        private val TEXT_PASSWORD_VARIATIONS = setOf(
            InputType.TYPE_TEXT_VARIATION_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
            InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
        )
        private val USERNAME_VARIATIONS = setOf(
            InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
            InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS
        )
    }
}

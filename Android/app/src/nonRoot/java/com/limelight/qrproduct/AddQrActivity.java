package com.limelight.qrproduct;

import android.content.Intent;
import android.os.SystemClock;
import com.limelight.R;
import com.limelight.qr.NativeScanActivity;
import com.limelight.utils.LinkDeskQrInvitation;
import com.limelight.utils.QrPendingNotice;

/** Private activity. Never return the raw QR, invitation ID, fingerprint, URI, or device identity. */
public final class AddQrActivity extends NativeScanActivity {
    @Override protected void reviewDecodedText(String text) {
        long now = System.currentTimeMillis();
        try {
            LinkDeskQrInvitation invite = LinkDeskQrInvitation.parse(text, now / 1000);
            QrPendingNotice notice = QrPendingNotice.fromScan(
                    invite.expiresAtSeconds, now, SystemClock.elapsedRealtime());
            if (notice == null) { showReviewMessage(getString(R.string.ldqr_expired)); return; }
            setResult(RESULT_OK, new Intent()
                    .putExtra(QrPendingNotice.EXPIRY, invite.expiresAtSeconds)
                    .putExtra(QrPendingNotice.DEADLINE, notice.elapsedDeadlineMs));
            finish();
        } catch (LinkDeskQrInvitation.InvalidInvitation e) {
            showReviewMessage(getString(e.reason == LinkDeskQrInvitation.Reason.EXPIRED ? R.string.ldqr_expired :
                    e.reason == LinkDeskQrInvitation.Reason.TOO_FAR_IN_FUTURE ||
                    e.reason == LinkDeskQrInvitation.Reason.INVALID_CLOCK ? R.string.ldqr_clock : R.string.ldqr_invalid));
        }
    }
}

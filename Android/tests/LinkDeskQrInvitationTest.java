import com.limelight.utils.LinkDeskQrInvitation;
import com.limelight.utils.LinkDeskQrInvitation.InvalidInvitation;
import com.limelight.utils.LinkDeskQrInvitation.Reason;

public final class LinkDeskQrInvitationTest {
    private static final String ID = "0123456789abcdef".repeat(2);
    private static final String PIN = "fedcba9876543210".repeat(4);
    private static final long NOW = 1800000000L;
    private static final String PREFIX = "linkdesk-pair:1:";
    private static int assertions;

    private static String wire(String id, String pin, String expiry) {
        return PREFIX + id + ":" + pin + ":" + expiry;
    }

    private static void check(boolean b, String name) {
        assertions++;
        if (!b) throw new AssertionError(name);
    }

    private static void reject(String text, long now, Reason reason) {
        try {
            LinkDeskQrInvitation.parse(text, now);
            throw new AssertionError("Unexpected acceptance");
        } catch (InvalidInvitation e) {
            check(e.reason == reason, "Wrong failure kind");
            check(!e.getMessage().contains(ID) && !e.getMessage().contains(PIN), "Payload leaked in error");
        }
    }

    public static void main(String[] args) throws Exception {
        String end = "1800000120";
        String valid = wire(ID, PIN, end);
        LinkDeskQrInvitation invite = LinkDeskQrInvitation.parse(valid, NOW);
        check(invite.inviteId.equals(ID), "Identifier changed");
        check(invite.certificateSha256.equals(PIN), "Pin changed");
        check(invite.expiresAtSeconds == NOW + 120, "Expiry changed");
        check(!invite.toString().contains(ID) && !invite.toString().contains(PIN), "Payload leaked in toString");
        check(LinkDeskQrInvitation.parse(wire(ID, PIN, "1800000001"), NOW).expiresAtSeconds == NOW + 1, "+1 acceptance");
        reject(valid, NOW + 120, Reason.EXPIRED);
        reject(valid, NOW + 121, Reason.EXPIRED);
        reject(valid, NOW - 1, Reason.TOO_FAR_IN_FUTURE);
        reject(valid, Long.MAX_VALUE, Reason.EXPIRED);
        reject(valid, Long.MIN_VALUE, Reason.INVALID_CLOCK);

        for (String text : new String[] {null, "", "https://example.invalid", valid.replace(":1:", ":2:"),
                " " + valid, valid + " ", valid + "\n", valid + ":",
                valid.replace("linkdesk-pair", "LINKDESK-PAIR"), wire(ID.substring(1), PIN, end),
                wire(ID + "a", PIN, end), wire(ID.toUpperCase(java.util.Locale.ROOT), PIN, end),
                wire(ID, PIN.substring(1), end), wire(ID, PIN + "f", end),
                wire(ID, PIN.replace('e', 'E'), end), wire(ID.replace('f', 'g'), PIN, end),
                wire(ID.replace('0', '\u0000'), PIN, end), wire(ID, PIN, "180000012"),
                wire(ID, PIN, "+800000120"), wire(ID, PIN, "18000001200"),
                wire(ID, PIN, "180000012\uff10"), valid + "#p", valid.replace(':', '\uff1a'),
                "a".repeat(129), "a".repeat(8192)}) {
            reject(text, NOW, Reason.MALFORMED);
        }
        // No normalization: every character must belong to that field's exact ASCII alphabet.
        for (int i = 0; i < valid.length(); i++) {
            reject(valid.substring(0, i) + '\u202e' + valid.substring(i + 1), NOW, Reason.MALFORMED);
        }
        System.out.println("LinkDeskQrInvitationTest: " + assertions + " assertions passed");
    }
}

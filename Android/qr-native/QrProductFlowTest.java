import com.google.zxing.BarcodeFormat;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.qrcode.QRCodeWriter;
import com.limelight.qr.QrLuma;
import com.limelight.utils.LinkDeskQrInvitation;
import com.limelight.utils.QrPendingNotice;
import java.awt.image.BufferedImage;
import java.io.File;
import javax.imageio.ImageIO;

/** Product decoder and purely local, never-authorizing receipt lifecycle. Desktop JVM fixtures only. */
public final class QrProductFlowTest {
    static int count;
    static final long NOW = 1800000000000L, ELAPSED = 1000;
    static void check(boolean ok) { if (!ok) throw new AssertionError("check " + (count + 1)); ++count; }
    static byte[] luma(String wire) throws Exception {
        BitMatrix m = new QRCodeWriter().encode(wire, BarcodeFormat.QR_CODE, 410, 410);
        byte[] y = new byte[410*410];
        for (int r=0;r<410;r++) for (int c=0;c<410;c++) y[r*410+c] = (byte)(m.get(c,r)?0:255);
        return y;
    }
    static void refused(String wire, long now) throws Exception {
        try { LinkDeskQrInvitation.parse(QrLuma.read(luma(wire),410,410), now/1000); throw new AssertionError("accepted"); }
        catch (LinkDeskQrInvitation.InvalidInvitation e) { ++count; }
    }
    public static void main(String[] args) throws Exception {
        String wire = "linkdesk-pair:1:" + "0123456789abcdef".repeat(2) + ":" + "fedcba9876543210".repeat(4) + ":1800000120";
        String text = QrLuma.read(luma(wire),410,410);
        check(wire.equals(text));
        LinkDeskQrInvitation inv = LinkDeskQrInvitation.parse(text, NOW/1000);
        long exp = inv.expiresAtSeconds;
        QrPendingNotice sender = QrPendingNotice.fromScan(exp,NOW,ELAPSED);
        check(sender != null && sender.elapsedDeadlineMs == ELAPSED+120000);
        QrPendingNotice card = QrPendingNotice.fromResult(exp,sender.elapsedDeadlineMs,NOW+100,ELAPSED+100);
        check(card != null && card.remainingSeconds(NOW+100,ELAPSED+100)==120);
        check(card.remainingSeconds(NOW+119999,ELAPSED+119999)==1);
        check(card.remainingSeconds(NOW+120000,ELAPSED+200)==0);
        check(card.remainingSeconds(NOW+1000,ELAPSED+120000)==0);
        check(card.remainingSeconds(NOW-20000,ELAPSED+100)==0);
        check(card.remainingSeconds(NOW+100,ELAPSED+115000)==5);
        check(QrPendingNotice.fromScan(exp,NOW-1,ELAPSED)==null);
        check(QrPendingNotice.fromScan(exp,NOW+120000,ELAPSED)==null);
        check(QrPendingNotice.fromScan(exp,NOW,-1)==null);
        check(QrPendingNotice.fromScan(exp,NOW,Long.MAX_VALUE)==null);
        check(QrPendingNotice.fromScan(Long.MAX_VALUE,NOW,0)==null);
        check(QrPendingNotice.fromResult(exp,Long.MIN_VALUE,NOW,0)==null);
        check(QrPendingNotice.fromResult(exp,Long.MAX_VALUE,NOW,0)==null);
        check(QrPendingNotice.fromResult(exp,ELAPSED,NOW,ELAPSED)==null);
        check(QrPendingNotice.fromResult(-1,ELAPSED,NOW,0)==null);
        check(QrPendingNotice.fromResult(exp,120001,NOW,0)==null);
        check(QrLuma.read(null,640,480)==null);
        check(QrLuma.read(new byte[100],640,480)==null);
        check(QrLuma.read(new byte[640*480],640,480)==null);
        check(!QrLuma.validDimensions(Integer.MAX_VALUE, 2));
        refused("https://example.invalid",NOW); refused(wire,NOW+120000); refused(wire,NOW-1000);
        if (args.length==1) {
            BufferedImage png=ImageIO.read(new File(args[0]));
            int w=png.getWidth(),h=png.getHeight();
            check(QrLuma.validDimensions(w,h));
            byte[] y=new byte[w*h];
            for (int j=0;j<h;j++) for (int i=0;i<w;i++) y[j*w+i]=(byte)(png.getRGB(i,j)&255);
            check(LinkDeskQrInvitation.parse(QrLuma.read(y,w,h),NOW/1000).expiresAtSeconds==exp);
        }
        System.out.println("PASS product QR and local pending flow: " + count + " checks");
    }
}

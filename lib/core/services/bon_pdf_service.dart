// ============================================================
//  BonPdfService — Enterprise Edition  (AR + FR uniquement)
//  Smart Port | Bon de Livraison
//
//  RÈGLE CRITIQUE — texte bilingue :
//    • Chaque fragment arabe   → pw.Text(..., textDirection: rtl)
//    • Chaque fragment français → pw.Text(..., textDirection: ltr)
//    • JAMAIS de mélange arabe+français dans un seul pw.Text
// ============================================================

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';

// ── نموذج البيانات ────────────────────────────────────────
class BonData {
  final String id;
  final String qrToken;
  final String driverName;
  final String driverPhone;
  final double driverScore;
  final String containerNo;
  final String containerSize;
  final String status;
  final DateTime assignedAt;
  final String agentEmail;
  final String portName;
  final String agentLabel;

  const BonData({
    required this.id,
    required this.qrToken,
    required this.driverName,
    required this.driverPhone,
    required this.driverScore,
    required this.containerNo,
    required this.containerSize,
    required this.status,
    required this.assignedAt,
    required this.agentEmail,
    required this.portName,
    required this.agentLabel,
  });
}

// ============================================================
//  BonPdfService
// ============================================================
class BonPdfService {

  // ── Palette ───────────────────────────────────────────────
  static const _navyDeep  = PdfColor.fromInt(0xFF0A1628);
  static const _navyMid   = PdfColor.fromInt(0xFF0D2137);
  static const _navyLight = PdfColor.fromInt(0xFF1A3A5C);

  static const _gold      = PdfColor.fromInt(0xFFC9A84C);
  static const _goldLight = PdfColor.fromInt(0xFFE8D5A3);
  static const _goldPale  = PdfColor.fromInt(0xFFFBF6EC);

  static const _green     = PdfColor.fromInt(0xFF1A7F5A);
  static const _greenBg   = PdfColor.fromInt(0xFFE8F5F0);
  static const _amber     = PdfColor.fromInt(0xFFB45309);
  static const _amberBg   = PdfColor.fromInt(0xFFFEF3E2);
  static const _blue      = PdfColor.fromInt(0xFF1E5FA6);
  static const _blueBg    = PdfColor.fromInt(0xFFE8F0FA);
  static const _red       = PdfColor.fromInt(0xFFB91C1C);
  static const _redBg     = PdfColor.fromInt(0xFFFEE9E9);

  static const _white     = PdfColor.fromInt(0xFFFFFFFF);
  static const _bgPage    = PdfColor.fromInt(0xFFF7F8FA);
  static const _bgCard    = PdfColor.fromInt(0xFFFFFFFF);
  static const _border    = PdfColor.fromInt(0xFFE2E8F0);
  static const _borderMed = PdfColor.fromInt(0xFFCBD5E1);

  static const _textHead  = PdfColor.fromInt(0xFF0A1628);
  static const _textBody  = PdfColor.fromInt(0xFF1E293B);
  static const _textMuted = PdfColor.fromInt(0xFF64748B);
  static const _textLight = PdfColor.fromInt(0xFF94A3B8);

  // ── Alias de direction pour lisibilité ────────────────────
  static const _ltr = pw.TextDirection.ltr;
  static const _rtl = pw.TextDirection.rtl;

  // ── توليد PDF ────────────────────────────────────────────
  static Future<Uint8List> generateBon(BonData data) async {
    pw.Font? cairoReg;
    pw.Font? cairoBold;
    try {
      cairoReg  = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
      cairoBold = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    } catch (_) {}

    final doc = pw.Document(
      title: 'Bon de Livraison — ${data.containerNo}',
      author: data.agentEmail,
    );

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(0),
      // الصفحة RTL — العربية هي اللغة الرئيسية
      textDirection: _rtl,
      theme: pw.ThemeData(
        defaultTextStyle: pw.TextStyle(
          font: cairoReg,
          fontBold: cairoBold,
          color: _textBody,
          fontSize: 9.5,
        ),
      ),
      build: (ctx) => _buildPage(ctx, data, cairoBold),
    ));

    return doc.save();
  }

  // ════════════════════════════════════════════════════════════
  //  PAGE
  // ════════════════════════════════════════════════════════════
  static pw.Widget _buildPage(pw.Context ctx, BonData data, pw.Font? bold) {
    return pw.Container(
      color: _bgPage,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [

          /// 🔷 HEADER
          _buildHeader(data, bold),

          /// 🔶 STATUS BAR
          _buildStatusBar(data, bold),

          /// 📄 BODY (يأخذ المساحة الرئيسية)
          pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [

                  /// 🧾 META INFO
                  _buildMetaRow(data, bold),

                  pw.SizedBox(height: 12),

                  /// 📦 QR + CONTAINER
                  _buildQrAndContainer(data, bold),

                  pw.SizedBox(height: 12),

                  /// 🚚 DRIVER INFO
                  _buildDriverSection(data, bold),

                  /// ✨ يدفع التوقيع للأسفل

                  /// ✍️ SIGNATURE
                  _buildSignatureRow(bold),
                ],
              ),
            ),
          /// 🔻 FOOTER (ثابت أسفل الصفحة)
          _buildFooter(data, bold),
        ],
      ),
    );
  }
  // ════════════════════════════════════════════════════════════
  //  EN-TÊTE / الترويسة
  // ════════════════════════════════════════════════════════════
  static pw.Widget _buildHeader(BonData data, pw.Font? bold) {
    return pw.Stack(
      children: [
        pw.Container(
          height: 86,
          decoration: const pw.BoxDecoration(
            gradient: pw.LinearGradient(
              begin: pw.Alignment.topLeft,
              end: pw.Alignment.bottomRight,
              colors: [_navyDeep, _navyMid],
            ),
          ),
        ),
        // شريط ذهبي علوي
        pw.Container(
          height: 3.5,
          decoration: const pw.BoxDecoration(
            gradient: pw.LinearGradient(
              colors: [_gold, _goldLight, _gold],
            ),
          ),
        ),
        pw.Positioned(
          top: 3.5, left: 0, right: 0, bottom: 0,
          child: pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                // ── الشعار ──
                pw.Row(
                  children: [
                    pw.Container(
                      width: 38, height: 38,
                      decoration: pw.BoxDecoration(
                        color: _gold,
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                      ),
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        'SP',
                        // نص لاتيني → LTR دائماً
                        textDirection: _ltr,
                        style: pw.TextStyle(
                          font: bold, color: _navyDeep, fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 10),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      children: [
                        // اسم لاتيني → LTR
                        pw.Text('Smart Port',
                          textDirection: _ltr,
                          style: pw.TextStyle(
                            font: bold, color: _white, fontSize: 17,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        // اسم الميناء عربي → RTL
                        pw.Text(data.portName,
                          textDirection: _rtl,
                          style: pw.TextStyle(color: _goldLight, fontSize: 8.5),
                        ),
                      ],
                    ),
                  ],
                ),
                // ── عنوان المستند ──
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    // عنوان فرنسي → LTR
                    pw.Text('BON DE LIVRAISON',
                      textDirection: _ltr,
                      style: pw.TextStyle(
                        font: bold, color: _gold, fontSize: 11,
                        fontWeight: pw.FontWeight.bold, letterSpacing: 1.2,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    // ترجمة عربية → RTL
                    pw.Text('وصل تسليم رسمي',
                      textDirection: _rtl,
                      style: pw.TextStyle(color: _goldLight, fontSize: 8.5),
                    ),
                    pw.SizedBox(height: 5),
                    pw.Container(width: 90, height: 1.5, color: _gold),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  //  BARRE DE STATUT / شريط الحالة
  // ════════════════════════════════════════════════════════════
  static pw.Widget _buildStatusBar(BonData data, pw.Font? bold) {
    final info = _getStatusInfo(data.status);
    return pw.Container(
      height: 28,
      color: info.barColor,
      padding: const pw.EdgeInsets.symmetric(horizontal: 20),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          // ── يسار: الحالة (FR + AR منفصلان) ──
          pw.Row(
            children: [
              pw.Container(
                width: 6, height: 6,
                decoration: const pw.BoxDecoration(
                  color: _white,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(3)),
                ),
              ),
              pw.SizedBox(width: 7),
              pw.Text(info.labelFr,                // فرنسي → LTR
                textDirection: _ltr,
                style: pw.TextStyle(
                  font: bold, color: _white, fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold, letterSpacing: 0.5,
                ),
              ),
              pw.SizedBox(width: 7),
              pw.Text('•',
                textDirection: _ltr,
                style: pw.TextStyle(color: _white.shade(0.5), fontSize: 8),
              ),
              pw.SizedBox(width: 7),
              pw.Text(info.labelAr,                // عربي → RTL
                textDirection: _rtl,
                style: pw.TextStyle(
                  font: bold, color: _white, fontSize: 8.5,
                ),
              ),
            ],
          ),
          // ── يمين: وصف الشريط (FR + AR منفصلان) ──
          pw.Row(
            children: [
              pw.Text('حالة الوثيقة',               // عربي → RTL
                textDirection: _rtl,
                style: pw.TextStyle(color: _white.shade(0.75), fontSize: 7.5),
              ),
              pw.SizedBox(width: 4),
              pw.Text('/',
                textDirection: _ltr,
                style: pw.TextStyle(color: _white.shade(0.5), fontSize: 7.5),
              ),
              pw.SizedBox(width: 4),
              pw.Text('Statut du document',          // فرنسي → LTR
                textDirection: _ltr,
                style: pw.TextStyle(color: _white.shade(0.75), fontSize: 7.5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  //  RÉFÉRENCE + DATE / المرجع والتاريخ
  // ════════════════════════════════════════════════════════════
  static pw.Widget _buildMetaRow(BonData data, pw.Font? bold) {
    final date  = _formatDate(data.assignedAt);
    final refNo = data.id.substring(0, 8).toUpperCase();

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: _bgCard,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
        border: pw.Border.all(color: _border, width: 0.8),
      ),
      child: pw.Row(
        children: [
          // ── رقم المرجع ──
          pw.Container(
            width: 120,
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: const pw.BoxDecoration(
              color: _navyDeep,
              borderRadius: pw.BorderRadius.only(
                topRight: pw.Radius.circular(10),
                bottomRight: pw.Radius.circular(10),
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // تسمية فرنسية → LTR
                pw.Text('Réf. Document',
                  textDirection: _ltr,
                  style: pw.TextStyle(color: _goldLight, fontSize: 7),
                ),
                // تسمية عربية → RTL
                pw.Text('رقم المرجع',
                  textDirection: _rtl,
                  style: pw.TextStyle(color: _goldLight, fontSize: 7),
                ),
                pw.SizedBox(height: 4),
                pw.Text('# $refNo',
                  textDirection: _ltr,
                  style: pw.TextStyle(
                    font: bold, color: _gold, fontSize: 12,
                    fontWeight: pw.FontWeight.bold, letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          // ── فاصل ──
          pw.Container(width: 1, height: 60, color: _border),
          // ── التاريخ ──
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _biLabel(fr: "Date d'assignation", ar: 'تاريخ التعيين', bold: bold),
                  pw.SizedBox(height: 4),
                  pw.Text(date,
                    textDirection: _ltr,
                    style: pw.TextStyle(
                      font: bold, color: _textBody, fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  //  QR + INFORMATIONS CONTENEUR / معلومات الحاوية
  // ════════════════════════════════════════════════════════════
  static pw.Widget _buildQrAndContainer(BonData data, pw.Font? bold) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // ── بطاقة QR ──
        pw.Container(
          width: 108,
          decoration: pw.BoxDecoration(
            color: _bgCard,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
            border: pw.Border.all(color: _border, width: 0.8),
          ),
          child: pw.Column(
            children: [
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 6),
                decoration: const pw.BoxDecoration(
                  color: _navyLight,
                  borderRadius: pw.BorderRadius.only(
                    topLeft: pw.Radius.circular(10),
                    topRight: pw.Radius.circular(10),
                  ),
                ),
                child: pw.Center(
                  child: pw.Text('QR • Vérification',   // لاتيني فقط → LTR
                    textDirection: _ltr,
                    style: pw.TextStyle(
                      font: bold, color: _goldLight, fontSize: 7,
                    ),
                  ),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(
                    errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                  ),
                  data: data.qrToken,
                  width: 84, height: 84,
                  color: _navyDeep,
                  backgroundColor: _white,
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: pw.Center(
                  child: pw.Text('امسح للتحقق',         // عربي → RTL
                    textDirection: _rtl,
                    style: pw.TextStyle(color: _textMuted, fontSize: 7),
                  ),
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        // ── بطاقات المعلومات ──
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildInfoTile(
                fr: 'Conteneur', ar: 'الحاوية',
                value: data.containerNo,
                accentColor: _navyDeep, bold: bold, isLarge: true,
              ),
              pw.SizedBox(height: 8),
              _buildInfoTile(
                fr: 'Taille', ar: 'الحجم',
                value: data.containerSize,
                accentColor: _navyLight, bold: bold,
              ),
              pw.SizedBox(height: 8),
              _buildInfoTile(
                fr: 'Agent', ar: 'الوكيل',
                value: data.agentLabel,
                accentColor: _gold, bold: bold,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  //  CHAUFFEUR / السائق
  // ════════════════════════════════════════════════════════════
  static pw.Widget _buildDriverSection(BonData data, pw.Font? bold) {
    final score      = data.driverScore;
    final scoreColor = score >= 85 ? _green  : score >= 65 ? _amber  : _red;
    final scoreBg    = score >= 85 ? _greenBg: score >= 65 ? _amberBg: _redBg;
    // تسمية مستوى الأداء — فرنسية فقط (كلمة واحدة بدون مشكلة اتجاه)
    final scoreLabel = score >= 85 ? 'Excellent' : score >= 65 ? 'Moyen' : 'Faible';
    final initial    = data.driverName.isNotEmpty ? data.driverName[0] : '?';

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: _bgCard,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
        border: pw.Border.all(color: _border, width: 0.8),
      ),
      child: pw.Column(
        children: [
          // ── رأس القسم ──
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: pw.BoxDecoration(
              color: _goldPale,
              borderRadius: const pw.BorderRadius.only(
                topLeft: pw.Radius.circular(10),
                topRight: pw.Radius.circular(10),
              ),
              border: pw.Border.all(color: _goldLight, width: 0.8),

            ),
            child: pw.Row(
              children: [
                pw.Container(
                  width: 3, height: 14,
                  decoration: const pw.BoxDecoration(
                    color: _gold,
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(2)),
                  ),
                ),
                pw.SizedBox(width: 8),
                // فرنسي → LTR
                pw.Text('Chauffeur Assigné',
                  textDirection: _ltr,
                  style: pw.TextStyle(
                    font: bold, color: _navyDeep, fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(width: 6),
                pw.Text('•',
                  textDirection: _ltr,
                  style: pw.TextStyle(color: _textMuted, fontSize: 8),
                ),
                pw.SizedBox(width: 6),
                // عربي → RTL
                pw.Text('السائق المعيَّن',
                  textDirection: _rtl,
                  style: pw.TextStyle(
                    font: bold, color: _navyDeep, fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          // ── محتوى السائق ──
          pw.Padding(
            padding: const pw.EdgeInsets.all(12),
            child: pw.Row(
              children: [
                // الأفاتار
                pw.Container(
                  width: 44, height: 44,
                  decoration: const pw.BoxDecoration(
                    gradient: pw.LinearGradient(
                      begin: pw.Alignment.topLeft,
                      end: pw.Alignment.bottomRight,
                      colors: [_navyLight, _navyMid],
                    ),
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(12)),
                  ),
                  alignment: pw.Alignment.center,
                  child: pw.Text(initial,
                    textDirection: _rtl,
                    style: pw.TextStyle(
                      font: bold, color: _gold, fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.SizedBox(width: 12),
                // الاسم والهاتف
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(data.driverName,
                        textDirection: _rtl,          // اسم عربي → RTL
                        style: pw.TextStyle(
                          font: bold, color: _textHead, fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: pw.BoxDecoration(
                          color: _border,
                          borderRadius: const pw.BorderRadius.all(
                              pw.Radius.circular(4)),
                        ),
                        child: pw.Text(data.driverPhone,
                          textDirection: _ltr,        // رقم الهاتف → LTR دائماً
                          style: pw.TextStyle(color: _textMuted, fontSize: 8.5),
                        ),
                      ),
                    ],
                  ),
                ),
                // مؤشر النقاط
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  decoration: pw.BoxDecoration(
                    color: scoreBg,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
                    border: pw.Border.all(
                        color: scoreColor.shade(0.3), width: 0.8),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text('${score.toInt()}',
                        textDirection: _ltr,
                        style: pw.TextStyle(
                          font: bold, color: scoreColor, fontSize: 22,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(scoreLabel,             // كلمة فرنسية واحدة → LTR
                        textDirection: _ltr,
                        style: pw.TextStyle(color: scoreColor, fontSize: 7),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  //  SIGNATURES / التوقيعات
  // ════════════════════════════════════════════════════════════
  static pw.Widget _buildSignatureRow(pw.Font? bold) {
    return pw.Row(
      children: [
        pw.Expanded(
          child: _buildSignatureBox(
            fr: 'Signature Agent', ar: 'توقيع الوكيل', bold: bold,
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: _buildSignatureBox(
            fr: 'Signature Chauffeur', ar: 'توقيع السائق', bold: bold,
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildSignatureBox({
    required String fr,
    required String ar,
    required pw.Font? bold,
  }) {
    return pw.Container(
      height: 68,
      decoration: pw.BoxDecoration(
        color: _bgCard,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
        border: pw.Border.all(color: _border, width: 0.8),
      ),
      child: pw.Column(
        children: [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: const pw.BoxDecoration(
              color: _navyDeep,
              borderRadius: pw.BorderRadius.only(
                topLeft: pw.Radius.circular(10),
                topRight: pw.Radius.circular(10),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(fr,                          // فرنسي → LTR
                  textDirection: _ltr,
                  style: pw.TextStyle(color: _goldLight, fontSize: 7),
                ),
                pw.Text(ar,                          // عربي → RTL
                  textDirection: _rtl,
                  style: pw.TextStyle(color: _goldLight, fontSize: 7),
                ),
              ],
            ),
          ),
          pw.Expanded(
            child: pw.Container(
              margin: const pw.EdgeInsets.fromLTRB(10, 8, 10, 6),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _borderMed, width: 0.8),

              ),
            ),
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  //  PIED DE PAGE / الذيل
  // ════════════════════════════════════════════════════════════
  static pw.Widget _buildFooter(BonData data, pw.Font? bold) {
    return pw.Column(
      children: [
        pw.Container(
          height: 1.5,
          decoration: const pw.BoxDecoration(
            gradient: pw.LinearGradient(
              colors: [_navyDeep, _gold, _navyDeep],
            ),
          ),
        ),
        pw.Container(
          height: 28,
          color: _navyDeep,
          padding: const pw.EdgeInsets.symmetric(horizontal: 20),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text('Smart Port © ${DateTime.now().year} — Tous droits réservés',
                textDirection: _ltr,                 // فرنسي → LTR
                style: pw.TextStyle(color: _textLight, fontSize: 7),
              ),
              pw.Text(data.agentEmail,
                textDirection: _ltr,                 // بريد إلكتروني → LTR
                style: pw.TextStyle(color: _goldLight, fontSize: 7),
              ),
              pw.Text(_formatDate(DateTime.now()),
                textDirection: _ltr,                 // أرقام التاريخ → LTR
                style: pw.TextStyle(color: _textLight, fontSize: 7),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  //  COMPOSANTS RÉUTILISABLES / مكونات قابلة لإعادة الاستخدام
  // ════════════════════════════════════════════════════════════

  /// بطاقة معلومات — التسمية مقسومة إلى FR و AR
  static pw.Widget _buildInfoTile({
    required String fr,          // التسمية الفرنسية
    required String ar,          // التسمية العربية
    required String value,
    required PdfColor accentColor,
    required pw.Font? bold,
    bool isLarge = false,
  }) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        color: _bgCard,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
        border: pw.Border.all(color: _border, width: 0.8),
      ),
      child: pw.Row(
        children: [
          // شريط ملون جانبي
          pw.Container(
            width: 3.5,
            height: isLarge ? 52 : 42,
            decoration: pw.BoxDecoration(
              color: accentColor,
              borderRadius: const pw.BorderRadius.only(
                topRight: pw.Radius.circular(8),
                bottomRight: pw.Radius.circular(8),
              ),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 7),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // ── التسمية: FR و AR في Row منفصلين ──
                  pw.Row(
                    children: [
                      pw.Text(fr,                    // فرنسي → LTR
                        textDirection: _ltr,
                        style: pw.TextStyle(color: _textMuted, fontSize: 7),
                      ),
                      pw.SizedBox(width: 4),
                      pw.Text('·',
                        textDirection: _ltr,
                        style: pw.TextStyle(color: _textLight, fontSize: 7),
                      ),
                      pw.SizedBox(width: 4),
                      pw.Text(ar,                    // عربي → RTL
                        textDirection: _rtl,
                        style: pw.TextStyle(color: _textMuted, fontSize: 7),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(value,
                    textDirection: _ltr,             // رقم/كود → LTR دائماً
                    style: pw.TextStyle(
                      font: bold, color: _textHead,
                      fontSize: isLarge ? 12 : 9.5,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: isLarge ? 1.5 : 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// تسمية ثنائية في سطرين — فرنسي فوق، عربي تحت
  static pw.Widget _biLabel({
    required String fr,
    required String ar,
    required pw.Font? bold,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(fr,
          textDirection: _ltr,
          style: pw.TextStyle(color: _textMuted, fontSize: 7),
        ),
        pw.Text(ar,
          textDirection: _rtl,
          style: pw.TextStyle(color: _textMuted, fontSize: 7),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  //  HELPERS
  // ════════════════════════════════════════════════════════════

  static _StatusInfo _getStatusInfo(String status) {
    switch (status) {
      case 'confirmed':   return _StatusInfo('CONFIRMÉ',     'مؤكد',         _green);
      case 'pending':     return _StatusInfo('EN ATTENTE',   'قيد الانتظار', _amber);
      case 'completed':   return _StatusInfo('COMPLÉTÉ',     'مكتمل',        _blue);
      case 'no_response': return _StatusInfo('SANS RÉPONSE', 'لا استجابة',   _red);
      default:            return _StatusInfo('REJETÉ',       'مرفوض',        _red);
    }
  }

  static String _formatDate(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '${dt.year}  $h:$m';
  }

  // ============================================================
  //  واجهات الاستخدام العلنية
  // ============================================================

  static Future<void> printBon(BonData data) async {
    final bytes = await generateBon(data);
    await Printing.layoutPdf(
      onLayout: (_) => bytes,
      name: 'Bon_${data.containerNo}_${data.id.substring(0, 6)}',
    );
  }

  static Future<void> shareBon(BonData data) async {
    final bytes = await generateBon(data);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'Bon_${data.containerNo}.pdf',
    );
  }

  static Future<String?> saveBon(BonData data) async {
    try {
      final bytes = await generateBon(data);
      final dir   = await getApplicationDocumentsDirectory();
      final path  = '${dir.path}/Bon_${data.containerNo}_${data.id.substring(0, 6)}.pdf';
      await File(path).writeAsBytes(bytes);
      await OpenFile.open(path);
      return path;
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> previewBytes(BonData data) async => generateBon(data);
}

// ── نموذج بيانات الحالة ───────────────────────────────────
class _StatusInfo {
  final String labelFr;
  final String labelAr;
  final PdfColor barColor;
  const _StatusInfo(this.labelFr, this.labelAr, this.barColor);
}

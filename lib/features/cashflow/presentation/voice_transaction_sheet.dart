import 'package:cham_cong/core/providers/app_providers.dart';
import 'package:cham_cong/core/theme/liquid_glass_theme.dart';
import 'package:cham_cong/core/utils/formatters.dart';
import 'package:cham_cong/core/widgets/glass_widgets.dart';
import 'package:cham_cong/features/cashflow/domain/cashflow_models.dart';
import 'package:cham_cong/features/cashflow/domain/voice_transaction_parser.dart';
import 'package:cham_cong/features/cashflow/presentation/transaction_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:speech_to_text/speech_to_text.dart';

Future<void> showVoiceTransactionSheet({
  required BuildContext context,
  required String cycleId,
}) {
  return showGlassSheet<void>(
    context: context,
    title: 'Thêm thu chi bằng giọng nói',
    builder: (ctx) => _VoiceTransactionSheetBody(cycleId: cycleId),
  );
}

class _VoiceTransactionSheetBody extends ConsumerStatefulWidget {
  final String cycleId;

  const _VoiceTransactionSheetBody({required this.cycleId});

  @override
  ConsumerState<_VoiceTransactionSheetBody> createState() =>
      _VoiceTransactionSheetBodyState();
}

class _VoiceTransactionSheetBodyState
    extends ConsumerState<_VoiceTransactionSheetBody> {
  final SpeechToText _speech = SpeechToText();
  final TextEditingController _transcriptCtrl = TextEditingController();

  bool _speechAvailable = false;
  bool _isListening = false;
  bool _saving = false;
  String _statusText = 'Chạm micro và nói, ví dụ: "Cơm trưa 45 nghìn đi làm"';

  @override
  void initState() {
    super.initState();
    _initSpeech();
  }

  @override
  void dispose() {
    _speech.stop();
    _transcriptCtrl.dispose();
    super.dispose();
  }

  Future<void> _initSpeech() async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => _isListening = false);
          }
        },
        onError: (err) {
          if (!mounted) return;
          setState(() {
            _isListening = false;
            _statusText = 'Chưa nhận được giọng nói (${err.errorMsg}). Bạn có thể thử lại hoặc gõ bên dưới.';
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _speechAvailable = available;
        if (!available) {
          _statusText = 'Thiết bị chưa bật nhận diện giọng nói. Bạn có thể gõ câu nhanh bên dưới để phân tích tự động.';
        }
      });
      if (available) {
        await _startListening();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _speechAvailable = false;
        _statusText = 'Không khởi tạo được micro. Hãy kiểm tra quyền Micro hoặc nhập câu mẫu bên dưới.';
      });
    }
  }

  Future<void> _startListening() async {
    if (!_speechAvailable) return;
    setState(() {
      _isListening = true;
      _statusText = 'Đang nghe tiếng Việt... Hãy nói món vừa mua và số tiền.';
    });
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        partialResults: true,
        localeId: 'vi_VN',
      ),
      onResult: (result) {
        if (!mounted) return;
        setState(() {
          _transcriptCtrl.text = result.recognizedWords;
        });
      },
    );
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _speech.stop();
      setState(() {
        _isListening = false;
        _statusText = 'Đã dừng nghe. Kiểm tra kết quả và bấm Lưu ngay.';
      });
    } else {
      await _startListening();
    }
  }

  Future<void> _saveParsed(ParsedVoiceTransaction parsed) async {
    if (parsed.amount == null || parsed.amount! <= 0 || _saving) return;
    setState(() => _saving = true);
    await ref.read(cashflowRepositoryProvider).addTransaction(
          cycleId: widget.cycleId,
          categoryId: parsed.categoryId,
          type: parsed.type,
          amount: parsed.amount!,
          title: parsed.title,
          isWorkRelated: parsed.isWorkRelated,
        );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openManualPrefilled(ParsedVoiceTransaction parsed) async {
    Navigator.of(context).pop();
    await showTransactionSheet(
      context: context,
      cycleId: widget.cycleId,
      initialType: parsed.type,
      initialAmount: parsed.amount,
      initialTitle: parsed.title,
      initialCategoryId: parsed.categoryId,
      initialIsWorkRelated: parsed.isWorkRelated,
    );
  }

  @override
  Widget build(BuildContext context) {
    final glass = context.glass;
    final categories = ref.watch(categoriesProvider).value ?? [];
    final catMap = {for (final c in categories) c.id: c.name};
    final transcript = _transcriptCtrl.text.trim();
    final parsed = transcript.isEmpty ? null : VoiceTransactionParser.parse(transcript);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Pulsing Mic Button
        Center(
          child: GestureDetector(
            onTap: _speechAvailable ? _toggleListening : _initSpeech,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isListening ? glass.error : glass.primary,
                boxShadow: [
                  BoxShadow(
                    color: (_isListening ? glass.error : glass.primary)
                        .withValues(alpha: 0.35),
                    blurRadius: _isListening ? 24 : 14,
                    spreadRadius: _isListening ? 4 : 0,
                  ),
                ],
              ),
              child: Icon(
                _isListening ? LucideIcons.mic : LucideIcons.mic,
                size: 30,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _statusText,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: glass.muted),
        ),
        const SizedBox(height: 12),

        TextField(
          controller: _transcriptCtrl,
          onChanged: (_) => setState(() {}),
          decoration: glassInputDecoration(
            context,
            label: 'Nội dung nhận diện / nhập nhanh',
            hint: 'Ví dụ: Cà phê sáng 35k đi làm',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final sample in [
              'Cơm trưa 45k đi làm',
              'Đổ xăng 70 nghìn đi làm',
              'Mua tai nghe 680k',
              'Thu nhập bán đồ cũ 500k',
            ])
              ActionChip(
                label: Text(sample, style: TextStyle(fontSize: 11, color: glass.foreground)),
                backgroundColor: glass.neutralBg,
                side: BorderSide.none,
                onPressed: () {
                  setState(() => _transcriptCtrl.text = sample);
                },
              ),
          ],
        ),

        if (parsed != null) ...[
          const SizedBox(height: 14),
          GlassCard(
            useBlur: false,
            isMuted: true,
            borderRadius: 14,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Kết quả phân tích tự động',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: glass.muted,
                      ),
                    ),
                    const Spacer(),
                    StatusPill(
                      label: switch (parsed.type) {
                        TransactionType.income => 'Thu nhập',
                        TransactionType.savingsTransfer => 'Tiết kiệm',
                        TransactionType.expense => 'Chi tiêu',
                      },
                      tone: parsed.type == TransactionType.income
                          ? StatusTone.success
                          : StatusTone.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  parsed.title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: glass.foreground,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${catMap[parsed.categoryId] ?? 'Khác'}${parsed.isWorkRelated ? ' · Tag: Đi làm' : ''}',
                      style: TextStyle(fontSize: 12, color: glass.muted),
                    ),
                    Text(
                      parsed.amount != null
                          ? AppFormatters.formatVnd(parsed.amount!)
                          : 'Chưa rõ số tiền',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: parsed.amount != null ? glass.primary : glass.error,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Chỉnh chi tiết',
                  variant: AppButtonVariant.outline,
                  expand: true,
                  onPressed: () => _openManualPrefilled(parsed),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: _saving ? 'Đang lưu...' : 'Lưu ngay',
                  icon: LucideIcons.check,
                  variant: AppButtonVariant.primary,
                  expand: true,
                  onPressed: (parsed.amount == null || _saving)
                      ? null
                      : () => _saveParsed(parsed),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

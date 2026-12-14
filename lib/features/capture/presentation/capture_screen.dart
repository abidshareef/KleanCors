import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/klean_formatters.dart';
import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/klean_badge.dart';
import '../../../core/widgets/klean_button.dart';
import '../../../core/widgets/klean_card.dart';
import '../../../core/widgets/klean_section_header.dart';
import '../../../core/widgets/klean_status_banner.dart';
import '../../../core/widgets/klean_text_field.dart';
import '../../../domain/models/capture_record.dart';
import '../../../services/device/image_capture_service.dart';
import '../../../services/device/ocr_service.dart';
import '../../../services/device/share_intent_service.dart';
import '../../../services/device/voice_capture_service.dart';
import 'extraction_review_sheet.dart';

enum _CaptureMode { text, image, voice }

/// Multi-modal Intelligent Capture screen supporting text paste, camera/gallery
/// OCR, voice dictation, and incoming Android share intents.
class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key});

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> {
  final _textFormKey = GlobalKey<FormState>();
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _ocrTextController = TextEditingController();
  final TextEditingController _voiceController = TextEditingController();

  _CaptureMode _mode = _CaptureMode.text;
  bool _isExtracting = false;
  bool _isRunningOcr = false;
  bool _isListening = false;
  bool _showRecentCaptures = false;
  bool _fromSharedIntent = false;

  CapturedImageResult? _capturedImage;
  int? _ocrLineCount;
  String? _statusMessage;
  KleanBannerSeverity _statusSeverity = KleanBannerSeverity.info;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = ref.read(pendingShareProvider);
      if (pending != null && !pending.isEmpty) {
        _consumeSharedPayload(pending);
      }
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _ocrTextController.dispose();
    _voiceController.dispose();
    super.dispose();
  }

  Future<void> _consumeSharedPayload(SharedPayload payload) async {
    ref.read(pendingShareProvider.notifier).clear();
    if (!mounted) return;

    setState(() {
      _fromSharedIntent = true;
      _statusMessage = 'Loaded shared content from another app.';
      _statusSeverity = KleanBannerSeverity.info;
    });

    if (payload.hasImage && payload.imagePath != null) {
      try {
        final file = XFile(payload.imagePath!);
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        setState(() {
          _mode = _CaptureMode.image;
          _capturedImage = CapturedImageResult(
            bytes: bytes,
            path: payload.imagePath,
            mimeType: 'image/jpeg',
            name: file.name.isNotEmpty ? file.name : 'shared_image.jpg',
          );
          if (payload.hasText) {
            _ocrTextController.text = payload.text!;
          }
        });
        await _runOcrOnPath(payload.imagePath);
        return;
      } catch (_) {
        // Fall through to text if image bytes could not be read.
      }
    }

    if (payload.hasText) {
      setState(() {
        _mode = _CaptureMode.text;
        _textController.text = payload.text!;
      });
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      setState(() {
        _statusMessage = 'Clipboard has no plain text to paste.';
        _statusSeverity = KleanBannerSeverity.warning;
      });
      return;
    }
    setState(() {
      _textController.text = text;
      _statusMessage = null;
    });
  }

  Future<void> _pickImage({required bool fromCamera}) async {
    setState(() => _statusMessage = null);
    final captureService = ref.read(imageCaptureServiceProvider);

    try {
      final result = fromCamera
          ? await captureService.pickFromCamera()
          : await captureService.pickFromGallery();
      if (result == null || !mounted) return;

      setState(() {
        _capturedImage = result;
        _ocrTextController.clear();
        _ocrLineCount = null;
      });

      await _runOcrOnPath(result.path);
    } on ImageCaptureException catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = error.message;
        _statusSeverity =
            error.code == ImageCaptureErrorCode.permissionDenied
                ? KleanBannerSeverity.warning
                : KleanBannerSeverity.error;
      });
    }
  }

  Future<void> _runOcrOnPath(String? path) async {
    final ocrService = ref.read(ocrServiceProvider);
    if (!ocrService.isSupported || path == null || path.trim().isEmpty) {
      setState(() {
        _statusMessage =
            'On-device OCR is only supported on Android and iOS. Tap Extract Tasks to use Gemini Vision (if configured) or add notes below.';
        _statusSeverity = KleanBannerSeverity.info;
      });
      return;
    }

    setState(() => _isRunningOcr = true);
    try {
      final ocrResult = await ocrService.extractTextFromPath(path);
      if (!mounted) return;
      setState(() {
        _ocrTextController.text = ocrResult.text;
        _ocrLineCount = ocrResult.lineCount;
        _statusMessage = ocrResult.hasText
            ? 'Extracted ${ocrResult.lineCount} lines of text. Review or edit before parsing.'
            : 'No readable text found by OCR. Tap Extract Tasks to analyze with Gemini Vision or enter details below.';
        _statusSeverity = ocrResult.hasText
            ? KleanBannerSeverity.success
            : KleanBannerSeverity.info;
      });
    } on OcrUnavailableException catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = error.message;
        _statusSeverity = KleanBannerSeverity.info;
      });
    } finally {
      if (mounted) setState(() => _isRunningOcr = false);
    }
  }

  Future<void> _toggleVoiceListening() async {
    final voice = ref.read(voiceCaptureServiceProvider);
    if (_isListening) {
      await voice.stopListening();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    setState(() => _statusMessage = null);

    try {
      final ready = await voice.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => _isListening = false);
          }
        },
        onError: (message, {bool permanent = false}) {
          if (!mounted) return;
          setState(() {
            _isListening = false;
            _statusMessage = message;
            _statusSeverity = permanent
                ? KleanBannerSeverity.warning
                : KleanBannerSeverity.error;
          });
        },
      );

      if (!ready || !mounted) return;

      setState(() => _isListening = true);
      await voice.startListening(
        onResult: (text, {required bool isFinal}) {
          if (!mounted) return;
          setState(() {
            _voiceController.text = text;
            if (isFinal) _isListening = false;
          });
        },
      );
    } on VoiceCaptureException catch (error) {
      if (!mounted) return;
      setState(() {
        _isListening = false;
        _statusMessage = error.message;
        _statusSeverity =
            error.code == VoiceCaptureErrorCode.permissionDenied
                ? KleanBannerSeverity.warning
                : KleanBannerSeverity.error;
      });
    }
  }

  Future<void> _extractTasks() async {
    String inputText = '';
    Uint8List? imageBytes;
    String? imageMimeType;
    String? imagePath;
    String? extractedText;
    late final CaptureType captureType;

    switch (_mode) {
      case _CaptureMode.text:
        if (!(_textFormKey.currentState?.validate() ?? false)) return;
        inputText = _textController.text.trim();
        captureType =
            _fromSharedIntent ? CaptureType.shared : CaptureType.text;
      case _CaptureMode.image:
        final img = _capturedImage;
        final ocrText = _ocrTextController.text.trim();
        if (img == null && ocrText.isEmpty) {
          setState(() {
            _statusMessage =
                'Capture or choose an image first before extracting tasks.';
            _statusSeverity = KleanBannerSeverity.warning;
          });
          return;
        }
        inputText = ocrText;
        extractedText = ocrText.isEmpty ? null : ocrText;
        imageBytes = img?.bytes;
        imageMimeType = img?.mimeType;
        imagePath = img?.path;
        captureType =
            _fromSharedIntent ? CaptureType.shared : CaptureType.image;
      case _CaptureMode.voice:
        final transcript = _voiceController.text.trim();
        if (transcript.isEmpty) {
          setState(() {
            _statusMessage =
                'Dictate or type a voice transcript before extracting tasks.';
            _statusSeverity = KleanBannerSeverity.warning;
          });
          return;
        }
        inputText = transcript;
        captureType = CaptureType.voice;
    }

    setState(() {
      _isExtracting = true;
      _statusMessage = null;
    });

    try {
      final config = ref.read(apiConfigProvider).value ??
          await ref.read(apiConfigStoreProvider).load();
      final result = await ref.read(taskExtractionServiceProvider).extractTasks(
            inputText: inputText,
            imageBytes: imageBytes,
            imageMimeType: imageMimeType,
            now: DateTime.now(),
            config: config,
          );
      if (!mounted) return;
      setState(() => _isExtracting = false);

      final saved = await showExtractionReviewSheet(
        context,
        extractionResult: result,
        captureType: captureType,
        rawContent: inputText.isNotEmpty
            ? inputText
            : (_capturedImage?.name ?? 'Image capture'),
        imagePath: imagePath,
        extractedText: extractedText,
      );

      if (saved && mounted) {
        _textController.clear();
        _ocrTextController.clear();
        _voiceController.clear();
        setState(() {
          _capturedImage = null;
          _ocrLineCount = null;
          _fromSharedIntent = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Saved to your tasks and captures.'),
            action: SnackBarAction(
              label: 'View Tasks',
              onPressed: () => context.go(AppRoutes.tasks),
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isExtracting = false;
        _statusMessage = KleanFormatters.friendlyError(error);
        _statusSeverity = KleanBannerSeverity.error;
      });
    }
  }

  Future<void> _reExtractCapture(CaptureRecord record) async {
    setState(() {
      _mode = _CaptureMode.text;
      _textController.text =
          record.extractedText?.trim().isNotEmpty == true
              ? record.extractedText!
              : record.rawContent;
      _statusMessage = 'Loaded previous capture for re-extraction.';
      _statusSeverity = KleanBannerSeverity.info;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final capturesAsync = ref.watch(capturesProvider);

    ref.listen(pendingShareProvider, (previous, next) {
      if (next != null && !next.isEmpty) {
        _consumeSharedPayload(next);
      }
    });

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Capture Information'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(KleanSpacing.lg),
        children: <Widget>[
          SegmentedButton<_CaptureMode>(
            segments: const <ButtonSegment<_CaptureMode>>[
              ButtonSegment(
                value: _CaptureMode.text,
                label: Text('Text'),
                icon: Icon(Icons.notes_rounded, size: 18),
              ),
              ButtonSegment(
                value: _CaptureMode.image,
                label: Text('Scan Image'),
                icon: Icon(Icons.photo_camera_outlined, size: 18),
              ),
              ButtonSegment(
                value: _CaptureMode.voice,
                label: Text('Voice'),
                icon: Icon(Icons.mic_none_rounded, size: 18),
              ),
            ],
            selected: <_CaptureMode>{_mode},
            onSelectionChanged: (selection) {
              setState(() {
                _mode = selection.first;
                _statusMessage = null;
              });
            },
          ),
          const SizedBox(height: KleanSpacing.lg),

          if (_statusMessage != null) ...<Widget>[
            KleanStatusBanner(
              severity: _statusSeverity,
              message: _statusMessage!,
              onDismiss: () => setState(() => _statusMessage = null),
            ),
            const SizedBox(height: KleanSpacing.lg),
          ],

          if (_mode == _CaptureMode.text) _buildTextMode(context),
          if (_mode == _CaptureMode.image) _buildImageMode(context),
          if (_mode == _CaptureMode.voice) _buildVoiceMode(context),

          const SizedBox(height: KleanSpacing.lg),
          KleanPrimaryButton(
            label: 'Extract Tasks',
            icon: Icons.auto_awesome_outlined,
            isLoading: _isExtracting,
            expand: true,
            onPressed: _isExtracting ? null : _extractTasks,
          ),

          const SizedBox(height: KleanSpacing.xl),
          KleanSectionHeader(
            title: 'Recent Captures',
            actionLabel: _showRecentCaptures ? 'Hide' : 'Show',
            actionIcon: _showRecentCaptures
                ? Icons.expand_less_rounded
                : Icons.expand_more_rounded,
            onActionTap: () {
              setState(() => _showRecentCaptures = !_showRecentCaptures);
            },
          ),
          if (_showRecentCaptures) ...<Widget>[
            const SizedBox(height: KleanSpacing.md),
            capturesAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(KleanSpacing.lg),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (error, _) => KleanStatusBanner(
                severity: KleanBannerSeverity.error,
                message: KleanFormatters.friendlyError(error),
              ),
              data: (captures) {
                if (captures.isEmpty) {
                  return KleanCard(
                    child: Text(
                      'No captures saved yet. Extracted notes, screenshots, and voice transcripts appear here.',
                      style: context.text.bodyMedium,
                    ),
                  );
                }

                return Column(
                  children: <Widget>[
                    for (final record in captures.take(10)) ...<Widget>[
                      KleanCard(
                        padding: const EdgeInsets.all(KleanSpacing.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Icon(
                              _captureIcon(record.captureType),
                              size: 20,
                              color: colors.accent,
                            ),
                            const SizedBox(width: KleanSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    record.rawContent,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodyMedium?.copyWith(
                                      color: colors.inkPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: KleanSpacing.xs),
                                  Text(
                                    KleanFormatters.formatDeadline(
                                      record.createdAt,
                                    ),
                                    style: context.text.labelSmall?.tabular,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _reExtractCapture(record),
                              tooltip: 'Load into editor',
                              icon: const Icon(Icons.replay_rounded, size: 18),
                            ),
                            IconButton(
                              onPressed: () => ref
                                  .read(capturesProvider.notifier)
                                  .deleteCapture(record.id),
                              tooltip: 'Delete capture',
                              icon: Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: colors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: KleanSpacing.sm),
                    ],
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: KleanSpacing.xl),
        ],
      ),
    );
  }

  Widget _buildTextMode(BuildContext context) {
    final colors = context.colors;
    return Form(
      key: _textFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          KleanCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Paste emails, chat messages, or syllabus notes',
                        style: context.text.titleSmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _pasteFromClipboard,
                      icon: const Icon(Icons.content_paste_rounded, size: 16),
                      label: const Text('Paste'),
                    ),
                  ],
                ),
                const SizedBox(height: KleanSpacing.sm),
                KleanTextField(
                  controller: _textController,
                  hint:
                      'e.g., Submit CS 204 lab report by Friday 5pm (~90 mins) and email advisor tomorrow morning…',
                  minLines: 5,
                  maxLines: 10,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Enter or paste some text to extract tasks.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: KleanSpacing.md),
                Text(
                  'Try an example prompt:',
                  style: context.text.labelSmall?.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
                const SizedBox(height: KleanSpacing.xs),
                Wrap(
                  spacing: KleanSpacing.sm,
                  runSpacing: KleanSpacing.xs,
                  children: <Widget>[
                    ActionChip(
                      avatar: const Icon(Icons.school_outlined, size: 16),
                      label: const Text('Course syllabus'),
                      onPressed: () {
                        _textController.text =
                            'CS 204 Lab 3 report due Friday at 5pm (~90 mins). Review lecture slides tomorrow morning (30 mins), and email TA about grading rubric.';
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.work_outline_rounded, size: 16),
                      label: const Text('Work & errands'),
                      onPressed: () {
                        _textController.text =
                            'Send quarterly budget draft to Sarah by Thursday 2pm (45 mins). Pick up prescription today at 5:30pm, and book dentist checkup soon.';
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageMode(BuildContext context) {
    final colors = context.colors;
    final img = _capturedImage;

    return KleanCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Scan a flyer, whiteboard, or screenshot',
            style: context.text.titleSmall,
          ),
          const SizedBox(height: KleanSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: KleanSecondaryButton(
                  label: 'Camera',
                  icon: Icons.camera_alt_outlined,
                  onPressed: () => _pickImage(fromCamera: true),
                ),
              ),
              const SizedBox(width: KleanSpacing.sm),
              Expanded(
                child: KleanSecondaryButton(
                  label: 'Gallery',
                  icon: Icons.photo_library_outlined,
                  onPressed: () => _pickImage(fromCamera: false),
                ),
              ),
            ],
          ),
          if (img != null) ...<Widget>[
            const SizedBox(height: KleanSpacing.md),
            Stack(
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(KleanRadii.md),
                  child: Container(
                    width: double.infinity,
                    height: 180,
                    color: colors.surfaceSubtle,
                    child: Image.memory(
                      img.bytes,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Positioned(
                  top: KleanSpacing.sm,
                  right: KleanSpacing.sm,
                  child: IconButton.filledTonal(
                    onPressed: () {
                      setState(() {
                        _capturedImage = null;
                        _ocrTextController.clear();
                        _ocrLineCount = null;
                      });
                    },
                    tooltip: 'Remove image',
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ),
              ],
            ),
            const SizedBox(height: KleanSpacing.md),
          ],
          if (_isRunningOcr) ...<Widget>[
            const LinearProgressIndicator(),
            const SizedBox(height: KleanSpacing.sm),
            Text('Running on-device text recognition…',
                style: context.text.bodyMedium),
            const SizedBox(height: KleanSpacing.md),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Recognized or supplementary text',
                  style: context.text.labelLarge,
                ),
              ),
              if (_ocrLineCount != null)
                KleanBadge.neutral(
                  label: '$_ocrLineCount lines',
                  icon: Icons.text_fields_rounded,
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: KleanSpacing.sm),
          KleanTextField(
            controller: _ocrTextController,
            hint:
                'OCR text appears here on Android/iOS, or add context manually…',
            minLines: 3,
            maxLines: 7,
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceMode(BuildContext context) {
    final colors = context.colors;

    return KleanCard(
      child: Column(
        children: <Widget>[
          const SizedBox(height: KleanSpacing.sm),
          Semantics(
            button: true,
            label: _isListening ? 'Stop voice capture' : 'Start voice capture',
            child: InkWell(
              onTap: _toggleVoiceListening,
              borderRadius: BorderRadius.circular(KleanRadii.pill),
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isListening ? colors.dangerSoft : colors.accentSoft,
                  border: Border.all(
                    color: _isListening ? colors.danger : colors.accent,
                    width: 2,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                  size: 34,
                  color: _isListening ? colors.danger : colors.accent,
                ),
              ),
            ),
          ),
          const SizedBox(height: KleanSpacing.md),
          Text(
            _isListening
                ? 'Listening… Tap microphone to stop'
                : 'Tap microphone to dictate tasks',
            style: context.text.titleSmall?.copyWith(
              color: _isListening ? colors.danger : colors.inkPrimary,
            ),
          ),
          const SizedBox(height: KleanSpacing.lg),
          KleanTextField(
            controller: _voiceController,
            label: 'Transcript',
            hint: 'Spoken words appear here; you can edit before extracting…',
            minLines: 4,
            maxLines: 8,
          ),
        ],
      ),
    );
  }

  static IconData _captureIcon(CaptureType type) => switch (type) {
        CaptureType.text => Icons.notes_rounded,
        CaptureType.image => Icons.image_outlined,
        CaptureType.voice => Icons.mic_none_rounded,
        CaptureType.shared => Icons.ios_share_rounded,
      };
}

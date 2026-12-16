import 'package:flutter/material.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/tokens.dart';

class ChatComposer extends StatelessWidget {
  static const sendButtonKey = Key('chat-send-button');

  final TextEditingController controller;
  final bool isProcessing;
  final VoidCallback? onSend;
  final VoidCallback? onStop;

  const ChatComposer({
    super.key,
    required this.controller,
    this.isProcessing = false,
    this.onSend,
    this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.background),
      child: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Container(
                  decoration: BoxDecoration(
                    color: context.surface,
                    borderRadius: BorderRadius.circular(25),
                    border: Border.all(color: context.outline),
                  ),
                  child: TextField(
                    controller: controller,
                    enabled: !isProcessing,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Ask about INTRA...',
                      hintStyle: TextStyle(
                        color: context.muted,
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                    ),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) {
                      if (!isProcessing && controller.text.trim().isNotEmpty) {
                        onSend?.call();
                      }
                    },
                    style: TextStyle(
                      color: context.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final label = isProcessing ? 'Stop response' : 'Send message';
                final enabled = isProcessing || value.text.trim().isNotEmpty;
                final background = isProcessing
                    ? AppColors.error
                    : (enabled ? AppColors.primary : context.surface);
                final foreground = isProcessing
                    ? AppColors.onError
                    : (enabled ? AppColors.onPrimary : context.muted);

                return Semantics(
                  button: true,
                  enabled: enabled,
                  label: label,
                  child: Tooltip(
                    message: label,
                    child: InkResponse(
                      key: sendButtonKey,
                      onTap: isProcessing ? onStop : (enabled ? onSend : null),
                      radius: 24,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: AnimatedContainer(
                            duration: AppDurations.quick,
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: background,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isProcessing ? Icons.stop : Icons.arrow_upward,
                              color: foreground,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

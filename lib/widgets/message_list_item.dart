import 'package:flutter/material.dart';

import '../models/message.dart';
import 'ui_helpers.dart';

class MessageListItem extends StatelessWidget {
  final Message message;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool isSelected;

  const MessageListItem({
    super.key,
    required this.message,
    required this.onTap,
    this.onLongPress,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: isSelected ? colors.surfaceContainerHighest : Colors.transparent,
      child: Semantics(
        selected: isSelected,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: _buildContent(context),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unread = !message.seen;
    final weight = unread ? FontWeight.w700 : FontWeight.w400;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final code = message.verificationCode;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor:
                unread ? colors.primary : colors.surfaceContainerHighest,
            foregroundColor: unread ? colors.onPrimary : colors.onSurface,
            child:
                isSelected
                    ? const Icon(Icons.check, size: 20)
                    : Text(
                      message.senderInitials,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        message.senderName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: weight,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (message.hasAttachments)
                      Icon(
                        Icons.attach_file,
                        size: 14,
                        color: colors.onSurfaceVariant,
                        semanticLabel: 'Has attachments',
                      ),
                    Text(formatAge(message.createdAt), style: muted),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  message.subject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: weight,
                  ),
                ),
                if (message.preview.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    message.preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                ],
                if (code != null) ...[
                  const SizedBox(height: 8),
                  CodeButton(code: code),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

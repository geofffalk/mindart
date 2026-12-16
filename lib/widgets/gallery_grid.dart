import '../config/flavor.dart';
import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'drawing_sheet.dart';
import '../models/saved_session.dart';

/// Grid view of saved session artwork
class GalleryGrid extends StatelessWidget {
  final List<SavedSession> sessions;
  final void Function(SavedSession session) onSessionTap;
  final void Function(SavedSession session)? onSessionLongPress;
  final bool isEditMode;
  /// Scrolls away with the drawings (title, count, Edit).
  final Widget? header;

  const GalleryGrid({
    super.key,
    required this.sessions,
    required this.onSessionTap,
    this.onSessionLongPress,
    this.isEditMode = false,
    this.header,
  });

  @override
  Widget build(BuildContext context) {
    if (sessions.isEmpty) {
      final empty = Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.palette_outlined,
              size: 80,
              color: Colors.black26,
            ),
            const SizedBox(height: 16),
            Text(
              'Your Journal is empty',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppTheme.inkTextSoft,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Drawings from your meditations, and anything you draw, appear here',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
      return header == null ? empty : Column(children: [header!, Expanded(child: empty)]);
    }

    return CustomScrollView(
      // always scrollable, so pull-to-refresh works with few drawings
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, header == null ? 16 : 0, 16, 16),
          // two columns on a phone held upright, more when wider (landscape)
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 240,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 0.8,
            ),
            itemCount: sessions.length,
            itemBuilder: (context, index) {
              return _GalleryItem(
                session: sessions[index],
                onTap: () => onSessionTap(sessions[index]),
                onLongPress: onSessionLongPress != null
                    ? () => onSessionLongPress!(sessions[index])
                    : null,
                isEditMode: isEditMode,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _GalleryItem extends StatefulWidget {
  final SavedSession session;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool isEditMode;

  const _GalleryItem({
    required this.session,
    required this.onTap,
    this.onLongPress,
    this.isEditMode = false,
  });

  @override
  State<_GalleryItem> createState() => _GalleryItemState();
}

class _GalleryItemState extends State<_GalleryItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final firstDrawing = widget.session.validDrawings.isNotEmpty 
      ? widget.session.validDrawings.first 
      : null;

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      onLongPress: widget.onLongPress,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: AppTheme.primaryMedium,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF3B3326).withValues(alpha: 0.14),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  // Image preview
                  Expanded(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                      child: firstDrawing != null
                          // on the sheet it was made on, if that's not this look's
                          ? onSheet(sheetBehind(widget.session), Image.memory(
                              firstDrawing,
                              fit: BoxFit.cover,
                            ))
                          : Container(
                              color: Colors.black.withValues(alpha: 0.04),
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                                color: Colors.black26,
                                size: 40,
                              ),
                            ),
                    ),
                  ),
                  // Info section
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.session.displayTitle,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today,
                              size: 12,
                              color: AppTheme.inkTextSoft,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatDate(widget.session.sessionDate),
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppTheme.inkTextSoft,
                              ),
                            ),
                            const Spacer(),
                            if (widget.session.isStory)
                              Icon(Icons.movie_outlined, size: 16, color: AppTheme.calmBlue)
                            else if (widget.session.isAiImage)
                              Icon(Icons.auto_awesome_outlined, size: 16, color: AppTheme.calmBlue)
                            else if (widget.session.isFreeDrawing && Flavor.isInnerLands)
                              Icon(Icons.brush_outlined, size: 16, color: AppTheme.calmBlue)
                            // (Mind Art: an old free drawing just shows its date)
                            else if (widget.session.isFreeDrawing)
                              const SizedBox.shrink()
                            else
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.calmBlue.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${widget.session.drawingCount}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.calmBlue,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                    ],
                  ),
                ),
                // Delete badge in edit mode
                if (widget.isEditMode)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppTheme.highlight,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}

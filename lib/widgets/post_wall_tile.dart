import 'package:flutter/material.dart';
import '../cached_image.dart';
import '../models.dart';
import 'post_detail_screen.dart';
import 'post_media.dart';

final Map<String, double> _knownRatios = {};

const _radii = [
  BorderRadius.only(
    topLeft: Radius.circular(12),
    topRight: Radius.circular(12),
    bottomRight: Radius.circular(12),
    bottomLeft: Radius.circular(6),
  ),
  BorderRadius.only(
    topLeft: Radius.circular(10),
    topRight: Radius.circular(14),
    bottomRight: Radius.circular(8),
    bottomLeft: Radius.circular(14),
  ),
  BorderRadius.only(
    topLeft: Radius.circular(14),
    topRight: Radius.circular(8),
    bottomRight: Radius.circular(14),
    bottomLeft: Radius.circular(14),
  ),
  BorderRadius.only(
    topLeft: Radius.circular(8),
    topRight: Radius.circular(14),
    bottomRight: Radius.circular(12),
    bottomLeft: Radius.circular(14),
  ),
];

BorderRadius _radiusFor(int id) => _radii[id % _radii.length];

class PostWallTile extends StatelessWidget {
  const PostWallTile({
    super.key,
    required this.post,
    this.author,
    this.showCaption = true,
  });

  final Post post;
  final AppUser? author;
  final bool showCaption;

  @override
  Widget build(BuildContext context) {
    final hasImage = post.imageUrl != null && post.imageUrl!.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final caption = post.description.trim();

    final a = author;
    final full = a == null
        ? post
        : Post(
            id: post.id,
            userId: post.userId,
            description: post.description,
            imageUrl: post.imageUrl,
            resourceType: post.resourceType,
            likes: post.likes,
            authorName: a.fullName.isNotEmpty ? a.fullName : post.authorName,
            authorProfilePicUrl: a.profilePicUrl ?? post.authorProfilePicUrl,
          );

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PostDetailScreen(post: full)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: _radiusFor(post.id),
            child: hasImage
                ? _WallMedia(post: post)
                : Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 88),
                    color: scheme.surfaceContainerHighest,
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      post.description,
                      maxLines: 8,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
          ),
          if (showCaption && hasImage && caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
        ],
      ),
    );
  }
}

class _WallMedia extends StatefulWidget {
  const _WallMedia({required this.post});

  final Post post;

  @override
  State<_WallMedia> createState() => _WallMediaState();
}

class _WallMediaState extends State<_WallMedia> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  double? _ratio;

  String get _url => widget.post.isVideo
      ? videoPosterUrl(widget.post.imageUrl!)
      : widget.post.imageUrl!;

  @override
  void initState() {
    super.initState();
    _ratio = _knownRatios[_url];
    if (_ratio == null) _measure();
  }

  void _measure() {
    final url = _url;
    final stream = cachedImage(url).resolve(const ImageConfiguration());
    final listener = ImageStreamListener(
      (info, _) {
        final ratio = info.image.width / info.image.height;
        _knownRatios[url] = ratio;
        if (mounted) setState(() => _ratio = ratio);
      },
      onError: (_, _) {},
    );
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  @override
  void dispose() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) stream.removeListener(listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final video = widget.post.isVideo;
    final ratio = (_ratio ?? (video ? 0.8 : 1.0)).clamp(0.3, 1.9).toDouble();

    return AspectRatio(
      aspectRatio: ratio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: scheme.surfaceContainerHighest),
          Image(
            image: cachedImage(_url),
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              color: video ? Colors.black87 : scheme.surfaceContainerHighest,
              child: Icon(
                video ? Icons.play_circle_fill : Icons.broken_image_outlined,
                color: video ? Colors.white : scheme.onSurfaceVariant,
                size: video ? 40 : 24,
              ),
            ),
          ),
          if (video)
            const Positioned(
              top: 8,
              right: 8,
              child: Icon(Icons.play_circle_fill, color: Colors.white, size: 22),
            ),
        ],
      ),
    );
  }
}

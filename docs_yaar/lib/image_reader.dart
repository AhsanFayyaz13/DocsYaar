part of 'main.dart';

class _ImageReader extends StatefulWidget {
  const _ImageReader(this.file);
  final PickedDocument file;

  @override
  State<_ImageReader> createState() => _ImageReaderState();
}

class _ImageReaderState extends State<_ImageReader> {
  final transform = TransformationController();

  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.file.name, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: context.tr('Fit image'),
          icon: const Icon(Icons.fit_screen),
          onPressed: () => transform.value = Matrix4.identity(),
        ),
      ],
    ),
    body: SafeArea(
      child: InteractiveViewer(
        transformationController: transform,
        maxScale: 8,
        child: SizedBox.expand(
          child: Image(
            image: ResizeImage(
              MemoryImage(widget.file.bytes),
              width: 3072,
              height: 3072,
              policy: ResizeImagePolicy.fit,
            ),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stack) =>
                Center(child: Text(context.tr('Cannot display this image.'))),
          ),
        ),
      ),
    ),
  );
}

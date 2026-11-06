/// Cursor-paginated list: `{ items, nextCursor }`.
class Paged<T> {
  const Paged({required this.items, this.nextCursor});

  factory Paged.fromJson(Map<String, dynamic> json, T Function(Map<String, dynamic>) item) => Paged(
    items: (json['items'] as List<dynamic>? ?? const [])
        .map((e) => item(e as Map<String, dynamic>))
        .toList(growable: false),
    nextCursor: json['nextCursor'] as String?,
  );

  final List<T> items;
  final String? nextCursor;

  bool get hasMore => nextCursor != null;

  Paged<T> append(Paged<T> next) =>
      Paged(items: [...items, ...next.items], nextCursor: next.nextCursor);
}

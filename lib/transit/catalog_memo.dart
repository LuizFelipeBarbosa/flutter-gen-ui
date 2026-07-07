import 'package:flutter/widgets.dart';
import 'package:genui/genui.dart';

/// Returns the widget memoized on [data], parsing it at most once.
///
/// Catalog `widgetBuilder`s re-run on every surface rebuild, re-parsing
/// their JSON payload each time even though nothing changed. genui keeps a
/// component's `properties` map identity-stable across rebuilds and only
/// replaces it wholesale when a new definition arrives, so caching on an
/// [Expando] keyed by that map — a correct, self-invalidating memo — only
/// re-parses when the definition actually changes. Returning the identical
/// widget instance also lets Flutter skip rebuilding the subtree.
T memoizedCard<T extends Widget>(
  Expando<T> cache,
  Object data,
  T Function(JsonMap data) parse,
) {
  return cache[data] ??= parse(data as JsonMap);
}

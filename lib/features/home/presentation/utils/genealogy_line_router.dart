import 'dart:collection';
import 'dart:ui';

typedef GenealogySegment = (Offset, Offset);

/// Route only obstructed links, after every generation has been positioned.
class GenealogyLineRouter {
  GenealogyLineRouter(this.circles, this.labels);
  final List<Rect> circles;
  final List<Rect> labels;

  List<GenealogySegment> route(List<GenealogySegment> links) => [
    for (final (a, b) in links) ..._route(a, b),
  ];

  List<GenealogySegment> _route(Offset a, Offset b) {
    if (a == b) return [(a, b)];
    // The endpoint circles and their own labels are clipped by the painter.
    bool ownLabel(Rect r, Offset p) =>
        r.center.dx == p.dx && p.dy >= r.bottom && p.dy - r.bottom <= 38;
    final blocks = [
      for (final r in circles)
        if (!r.inflate(13).contains(a) && !r.inflate(13).contains(b))
          r.inflate(13),
      for (final r in labels)
        if (!ownLabel(r, a) &&
            !ownLabel(r, b) &&
            !r.inflate(1).contains(a) &&
            !r.inflate(1).contains(b))
          r.inflate(1),
    ];
    bool clear(Offset from, Offset to) {
      final span = Rect.fromPoints(from, to);
      return !blocks.any((r) => r.overlaps(span));
    }

    if ((a.dx == b.dx || a.dy == b.dy) && clear(a, b)) return [(a, b)];

    // Obstacle edges define the available lanes. Prefer short paths with
    // few elbows; a turn is more expensive than a small extra clearance.
    final xs = {
      a.dx,
      b.dx,
      for (final r in blocks) ...[r.left, r.right],
    }.toList()..sort();
    final ys = {
      a.dy,
      b.dy,
      for (final r in blocks) ...[r.top, r.bottom],
    }.toList()..sort();
    final queue = SplayTreeMap<double, List<(Offset, bool)>>();
    final costs = <(Offset, bool), double>{};
    final previous = <(Offset, bool), (Offset, bool)>{};
    for (final horizontal in [true, false]) {
      costs[(a, horizontal)] = 0;
      (queue[0.0] ??= []).add((a, horizontal));
    }
    while (queue.isNotEmpty) {
      final cost = queue.firstKey()!;
      final bucket = queue[cost]!;
      final current = bucket.removeLast();
      if (bucket.isEmpty) queue.remove(cost);
      if (cost != costs[current]) continue;
      final (point, horizontal) = current;
      if (point == b) {
        final path = <GenealogySegment>[];
        var end = b;
        var step = current;
        while (previous.containsKey(step)) {
          final prior = previous[step]!;
          if (prior.$2 != step.$2 || prior.$1 == a) {
            path.add((prior.$1, end));
            end = prior.$1;
          }
          step = prior;
        }
        return path.reversed.toList();
      }
      final x = xs.indexOf(point.dx);
      final y = ys.indexOf(point.dy);
      for (final next in [
        if (x > 0) Offset(xs[x - 1], point.dy),
        if (x + 1 < xs.length) Offset(xs[x + 1], point.dy),
        if (y > 0) Offset(point.dx, ys[y - 1]),
        if (y + 1 < ys.length) Offset(point.dx, ys[y + 1]),
      ]) {
        final across = next.dy == point.dy;
        final key = (next, across);
        final distance =
            cost + (next - point).distance + (horizontal == across ? 0 : 24);
        if (distance >= (costs[key] ?? double.infinity) ||
            !clear(point, next)) {
          continue;
        }
        costs[key] = distance;
        previous[key] = current;
        (queue[distance] ??= []).add(key);
      }
    }
    return [(a, b)];
  }
}

import '../event.dart';
import '../net.dart';

/// A ticket site. `list` gives the cards quickly (page by page); `details` fills one event from its
/// own page (tickets, venue, description) and returns false when the event should be dropped.
abstract class EventSource {
  String get name;
  Stream<List<Event>> list(Net net);
  Future<bool> details(Net net, Event e);
}

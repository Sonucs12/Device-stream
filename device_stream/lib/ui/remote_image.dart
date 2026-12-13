import 'package:flutter/widgets.dart';

import '../client/remote_client.dart';
import '../models/remote_entry.dart';

/// An image loaded straight from the host, without saving it.
NetworkImage remoteImage(RemoteClient client, RemoteEntry entry) =>
    NetworkImage(
      client.fileUri(entry.path).toString(),
      headers: client.headers,
    );

import 'package:http/http.dart' as http;

/// Creates an [http.Client] that streams response bytes incrementally.
http.Client createStreamingHttpClient() => http.Client();

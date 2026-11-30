# HTTP client

The HTTP client accepts seven methods and native URLSession cancellation. Request and resource timeouts use the saved 5 to 60 second value. The injectable transport sends bytes through a bounded parser with a 512 KiB response ceiling. The ephemeral session disables cookies, caching and stored URL credentials. The redirect delegate rejects every redirect. Unknown outcomes require reviewing the service before resending. No request is automatically retried.

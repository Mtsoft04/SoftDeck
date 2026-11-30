# Retry and timeout

The root deadline uses a monotonic clock. Each child and action also honors its remaining deadline. Retry is limited to explicitly classified safe reads and their bounded exponential backoff. The live navigation and audio paths never classify a side effect as a safe read.

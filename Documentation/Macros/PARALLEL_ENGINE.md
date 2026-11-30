# Parallel engine

A TaskGroup runs up to four pure sibling branches. A failure propagates when encountered, and cancellation unwinds unfinished siblings. Parallel branches keep separate variable contexts. Action dispatch, notifications, nested Macro calls, stop commands and nested parallel groups are rejected inside a parallel group.

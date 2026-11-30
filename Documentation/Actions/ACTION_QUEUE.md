# Action queue

The dispatcher admits up to four requests including one running action, with a maximum configurable capacity of eight. Each queued caller waits on a single bounded signal. Work is FIFO and the Applications UI submits one action at a time. The execution timer starts after admission to the running slot. While an uncooperative native callback is outstanding, the slot remains occupied. Per-device scheduling and queue expiry are pending remote integration.

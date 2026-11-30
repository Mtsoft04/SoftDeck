# Định dạng mã hóa

CryptoKit AES-GCM với nonce do CryptoKit sinh. Khóa gốc 256 bit. HKDF-SHA256 phân tách khóa theo mục đích backup và configuration. AAD gắn UUID workspace, UUID giao dịch, revision, mục đích, schema và key version. Máy chủ nhìn thấy metadata và kích thước ciphertext. Giới hạn client là 2 MiB plaintext và 3 MiB tệp envelope.

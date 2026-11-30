# Cách ly theo chủ sở hữu

RLS lọc SELECT qua `auth.uid()`. Người dùng đã xác thực chỉ được trực tiếp INSERT cột id; owner mặc định theo JWT đã xác thực. Quyền UPDATE, DELETE và đọc bảng receipt nằm ngoài quyền client. RPC được cấp EXECUTE cho authenticated, xác minh quyền sở hữu trước khi khóa dòng và giữ search_path rỗng. [Supabase Row Level Security](https://supabase.com/docs/guides/database/postgres/row-level-security)

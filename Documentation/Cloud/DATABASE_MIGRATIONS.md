# Migration

Migration duy nhất là `supabase/migrations/20261129000100_cloud_workspace.sql`. Nó tạo hai bảng, hai RLS policy và một RPC trong transaction. Kiểm tra các thay đổi quyền SQL trước khi áp dụng ở môi trường phát triển. Client hiểu envelope schema 1 và key version 1.

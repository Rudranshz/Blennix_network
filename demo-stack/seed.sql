SET session_replication_role = replica;

INSERT INTO public.restaurants (id, name, owner_user_id, is_active)
VALUES ('0e76f92e-0485-43eb-957a-3af74f380da2', 'Blennix Restaurant', '0fee139b-9dde-4999-bd53-9881d5513046', true)
ON CONFLICT (id) DO UPDATE SET owner_user_id = EXCLUDED.owner_user_id;

INSERT INTO public.branches (id, name, restaurant_id, manager_user_id, is_active)
VALUES ('d65c28f6-fcae-4de8-8834-e1d7dbe88a32', 'Blennix Branch', '0e76f92e-0485-43eb-957a-3af74f380da2', '0fee139b-9dde-4999-bd53-9881d5513046', true)
ON CONFLICT (id) DO UPDATE SET manager_user_id = EXCLUDED.manager_user_id;

INSERT INTO public.profiles (user_id, full_name, email, pos_pin, is_active)
VALUES ('0fee139b-9dde-4999-bd53-9881d5513046', 'Demo Manager', 'demo@blennix.local', '1234', true)
ON CONFLICT (user_id) DO UPDATE SET pos_pin = EXCLUDED.pos_pin, full_name = EXCLUDED.full_name;

INSERT INTO public.user_roles (user_id, role, branch_id, is_active)
SELECT '0fee139b-9dde-4999-bd53-9881d5513046', 'branch_manager'::app_role, 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true
WHERE NOT EXISTS (
  SELECT 1 FROM public.user_roles WHERE user_id = '0fee139b-9dde-4999-bd53-9881d5513046' AND branch_id = 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32'
);

-- ---- menu ----------------------------------------------------------------
INSERT INTO public.menu_categories (id, name, branch_id, is_active, sort_order) VALUES
  ('11111111-0000-0000-0000-000000000001','Starters',    'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, 1),
  ('11111111-0000-0000-0000-000000000002','Main Course', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, 2),
  ('11111111-0000-0000-0000-000000000003','Sides',       'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, 3),
  ('11111111-0000-0000-0000-000000000004','Desserts',    'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, 4),
  ('11111111-0000-0000-0000-000000000005','Beverages',   'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, 5),
  ('11111111-0000-0000-0000-000000000006','Add-ons',     'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, 6)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.menu_items (name, category_id, selling_price, cost_price, branch_id, is_active, is_available) VALUES
  ('Chicken Tikka',   '11111111-0000-0000-0000-000000000001', 280, 150, 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Paneer Tikka',    '11111111-0000-0000-0000-000000000001', 260, 130, 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Chicken Biryani', '11111111-0000-0000-0000-000000000002', 380, 190, 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Dal Tadka',       '11111111-0000-0000-0000-000000000002', 220, 90,  'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Butter Chicken',  '11111111-0000-0000-0000-000000000002', 360, 180, 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Butter Naan',     '11111111-0000-0000-0000-000000000003', 60,  20,  'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Jeera Rice',      '11111111-0000-0000-0000-000000000003', 150, 60,  'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Gulab Jamun',     '11111111-0000-0000-0000-000000000004', 120, 45,  'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Ice Cream',       '11111111-0000-0000-0000-000000000004', 150, 60,  'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Mango Shake',     '11111111-0000-0000-0000-000000000005', 220, 80,  'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Masala Chai',     '11111111-0000-0000-0000-000000000005', 40,  12,  'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true),
  ('Cheese',          '11111111-0000-0000-0000-000000000006', 30,  12,  'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true, true)
ON CONFLICT DO NOTHING;

-- ---- tables --------------------------------------------------------------
INSERT INTO public.restaurant_tables (table_number, seats, section, status, branch_id, is_active) VALUES
  (1, 4, 'Main', 'available', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true),
  (2, 4, 'Main', 'available', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true),
  (3, 2, 'Main', 'available', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true),
  (4, 6, 'Garden', 'available', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true),
  (5, 4, 'Garden', 'available', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true),
  (6, 8, 'Private', 'available', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true)
ON CONFLICT DO NOTHING;

-- ---- payment methods -----------------------------------------------------
INSERT INTO public.payment_methods (name, code, type, icon, branch_id, is_active) VALUES
  ('Swiggy', 'swiggy', 'aggregator', 'Bike', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true),
  ('Zomato', 'zomato', 'aggregator', 'Bike', 'd65c28f6-fcae-4de8-8834-e1d7dbe88a32', true)
ON CONFLICT DO NOTHING;

SET session_replication_role = origin;

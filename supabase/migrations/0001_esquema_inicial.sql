-- ============================================================================
-- 0001 · Esquema inicial (línea base de producción)
-- ============================================================================
-- Copia FIEL del esquema public de producción (diohrpjhwnbwjomntpjk), tomada el
-- 2026-11-29 con `supabase db dump --db-url ... --schema public`
-- (respaldo: _respaldos/PL125/2026-11-29_2307/esquema.sql, SHA-256 06B18A81…).
--
-- Reproduce producción TAL CUAL, incluidos sus problemas de seguridad, para que
-- local y producción partan del mismo punto:
--   · políticas "Full Access" USING (true) en config, reagents y transactions
--   · GRANT ALL a anon en las cuatro tablas; image_cache sin RLS
-- Se corrigen en migraciones siguientes (MEJORAS §2, revisión S-03).
--
-- En producción esta migración YA está aplicada: se marca con
-- `migration repair --status applied 0001` desde CI, nunca con db push.
-- ============================================================================



SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';


SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."config" (
    "key" "text" NOT NULL,
    "value" "text" NOT NULL
);


ALTER TABLE "public"."config" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."image_cache" (
    "hash" "text" NOT NULL,
    "result" "jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."image_cache" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."reagents" (
    "id" "text" NOT NULL,
    "name" "text" NOT NULL,
    "brand" "text" NOT NULL,
    "presentation" "text" NOT NULL,
    "current_stock" numeric NOT NULL,
    "min_stock" numeric NOT NULL,
    "department" "text" NOT NULL,
    "base_unit" "text" NOT NULL,
    "container_type" "text" NOT NULL,
    "quantity_per_container" numeric NOT NULL,
    "expiry_date" "text" NOT NULL,
    "is_ordered" boolean DEFAULT false,
    "last_updated" timestamp with time zone DEFAULT "now"() NOT NULL,
    "is_deleted" boolean DEFAULT false,
    "lot" "text",
    "cas" "text"
);


ALTER TABLE "public"."reagents" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."transactions" (
    "id" "text" NOT NULL,
    "reagent_id" "text",
    "reagent_name" "text" NOT NULL,
    "type" "text" NOT NULL,
    "quantity" numeric NOT NULL,
    "display_quantity" numeric NOT NULL,
    "display_unit" "text" NOT NULL,
    "analyst" "text" NOT NULL,
    "timestamp" timestamp with time zone DEFAULT "now"() NOT NULL,
    "verification_status" "text",
    "lot" "text",
    "reagent_brand" "text"
);


ALTER TABLE "public"."transactions" OWNER TO "postgres";


ALTER TABLE ONLY "public"."config"
    ADD CONSTRAINT "config_pkey" PRIMARY KEY ("key");



ALTER TABLE ONLY "public"."image_cache"
    ADD CONSTRAINT "image_cache_pkey" PRIMARY KEY ("hash");



ALTER TABLE ONLY "public"."reagents"
    ADD CONSTRAINT "reagents_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."transactions"
    ADD CONSTRAINT "transactions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."transactions"
    ADD CONSTRAINT "transactions_reagent_id_fkey" FOREIGN KEY ("reagent_id") REFERENCES "public"."reagents"("id");



CREATE POLICY "Full Access" ON "public"."config" USING (true) WITH CHECK (true);



CREATE POLICY "Full Access" ON "public"."reagents" USING (true) WITH CHECK (true);



CREATE POLICY "Full Access" ON "public"."transactions" USING (true) WITH CHECK (true);



ALTER TABLE "public"."config" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."reagents" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."transactions" ENABLE ROW LEVEL SECURITY;


GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



GRANT ALL ON TABLE "public"."config" TO "anon";
GRANT ALL ON TABLE "public"."config" TO "authenticated";
GRANT ALL ON TABLE "public"."config" TO "service_role";



GRANT ALL ON TABLE "public"."image_cache" TO "anon";
GRANT ALL ON TABLE "public"."image_cache" TO "authenticated";
GRANT ALL ON TABLE "public"."image_cache" TO "service_role";



GRANT ALL ON TABLE "public"."reagents" TO "anon";
GRANT ALL ON TABLE "public"."reagents" TO "authenticated";
GRANT ALL ON TABLE "public"."reagents" TO "service_role";



GRANT ALL ON TABLE "public"."transactions" TO "anon";
GRANT ALL ON TABLE "public"."transactions" TO "authenticated";
GRANT ALL ON TABLE "public"."transactions" TO "service_role";



ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";








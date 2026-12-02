-- ==============================================================================
-- ENABLE SUPABASE REALTIME PUBLICATION FOR PROFILES, CATEGORIES, AND BOOKMARKS
-- Ref: Milestone 5, Section 7 (Real-time synchronization across sanctuary chambers)
-- ==============================================================================

DO $$
BEGIN
    -- 1. Profiles Table (Instant author bio/pen name/avatar sync in Explore Scribes and CMS Admin)
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'profiles'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.profiles;
    END IF;

    -- 2. Categories Table (Instant taxonomy realm updates in Home, Explore, and CMS Admin)
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'categories'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.categories;
    END IF;

    -- 3. Bookmarks Table (Instant keepsakes sync across devices and CMS story counters)
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'bookmarks'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.bookmarks;
    END IF;
END $$;

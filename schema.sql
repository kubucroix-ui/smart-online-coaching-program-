-- Smart Online Coaching Program
-- PostgreSQL schema for Supabase with RLS policies

-- ENUM types
CREATE TYPE user_role_enum AS ENUM ('student', 'coach', 'admin');
CREATE TYPE course_level_enum AS ENUM ('beginner', 'intermediate', 'advanced');
CREATE TYPE course_visibility_enum AS ENUM ('public', 'private');
CREATE TYPE lesson_content_type_enum AS ENUM ('text', 'video', 'mixed');
CREATE TYPE enrollment_status_enum AS ENUM ('active', 'completed', 'dropped');
CREATE TYPE lesson_status_enum AS ENUM ('not_started', 'in_progress', 'completed');
CREATE TYPE question_type_enum AS ENUM ('multiple_choice', 'short_answer');
CREATE TYPE assignment_status_enum AS ENUM ('pending', 'accepted', 'completed', 'cancelled');

-- User profiles
CREATE TABLE user_profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id),
  role user_role_enum NOT NULL DEFAULT 'student',
  display_name text NOT NULL,
  avatar_url text,
  bio text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Courses
CREATE TABLE courses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  title text NOT NULL,
  slug text UNIQUE NOT NULL,
  description text,
  featured_image_url text,
  duration_estimate int,
  level course_level_enum NOT NULL DEFAULT 'beginner',
  visibility course_visibility_enum NOT NULL DEFAULT 'public',
  is_published boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Modules
CREATE TABLE modules (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  course_id uuid NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  title text NOT NULL,
  description text,
  sort_order int NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Lessons
CREATE TABLE lessons (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  module_id uuid NOT NULL REFERENCES modules(id) ON DELETE CASCADE,
  title text NOT NULL,
  content text,
  content_type lesson_content_type_enum NOT NULL DEFAULT 'text',
  video_url text,
  notes text,
  sort_order int NOT NULL DEFAULT 0,
  duration_minutes int,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Enrollments
CREATE TABLE enrollments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id),
  course_id uuid NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  enrollment_status enrollment_status_enum NOT NULL DEFAULT 'active',
  progress_percent numeric(5,2) NOT NULL DEFAULT 0,
  enrolled_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, course_id)
);

-- Lesson progress
CREATE TABLE lesson_progress (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id),
  lesson_id uuid NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
  status lesson_status_enum NOT NULL DEFAULT 'not_started',
  completed_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, lesson_id)
);

-- Quizzes
CREATE TABLE quizzes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lesson_id uuid NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
  title text NOT NULL,
  passing_score int NOT NULL DEFAULT 70,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Quiz questions
CREATE TABLE quiz_questions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quiz_id uuid NOT NULL REFERENCES quizzes(id) ON DELETE CASCADE,
  question_text text NOT NULL,
  question_type question_type_enum NOT NULL DEFAULT 'multiple_choice',
  options jsonb,
  correct_answer text,
  sort_order int NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Course assignments
CREATE TABLE course_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  coach_id uuid NOT NULL REFERENCES auth.users(id),
  student_id uuid NOT NULL REFERENCES auth.users(id),
  course_id uuid NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  assigned_at timestamptz NOT NULL DEFAULT now(),
  due_date timestamptz,
  assignment_status assignment_status_enum NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Lesson notes
CREATE TABLE lesson_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lesson_id uuid NOT NULL REFERENCES lessons(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id),
  content text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Indexes for performance
CREATE INDEX idx_courses_created_by ON courses(created_by);
CREATE INDEX idx_modules_course_id ON modules(course_id);
CREATE INDEX idx_lessons_module_id ON lessons(module_id);
CREATE INDEX idx_enrollments_user_course ON enrollments(user_id, course_id);
CREATE INDEX idx_lesson_progress_user_lesson ON lesson_progress(user_id, lesson_id);
CREATE INDEX idx_quizzes_lesson_id ON quizzes(lesson_id);
CREATE INDEX idx_quiz_questions_quiz_id ON quiz_questions(quiz_id);
CREATE INDEX idx_course_assignments_student_course ON course_assignments(student_id, course_id);
CREATE INDEX idx_lesson_notes_lesson_id ON lesson_notes(lesson_id);

-- Enable RLS and policies

-- user_profiles
ALTER TABLE user_profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "user_profiles_select" ON user_profiles
  FOR SELECT USING (true);
CREATE POLICY "user_profiles_modify_own" ON user_profiles
  FOR ALL USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

-- courses
ALTER TABLE courses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "courses_select_public_or_owner" ON courses
  FOR SELECT USING (
    visibility = 'public' OR created_by = auth.uid()
  );
CREATE POLICY "courses_insert_authenticated" ON courses
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL AND created_by = auth.uid());
CREATE POLICY "courses_modify_own" ON courses
  FOR UPDATE USING (created_by = auth.uid()) WITH CHECK (created_by = auth.uid());
CREATE POLICY "courses_delete_own" ON courses
  FOR DELETE USING (created_by = auth.uid());

-- modules
ALTER TABLE modules ENABLE ROW LEVEL SECURITY;
CREATE POLICY "modules_select_when_course_accessible" ON modules
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM courses
      WHERE id = course_id
        AND (visibility = 'public' OR created_by = auth.uid())
    )
  );
CREATE POLICY "modules_modify_owner_course" ON modules
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM courses
      WHERE id = course_id AND created_by = auth.uid()
    )
  ) WITH CHECK (
    EXISTS (
      SELECT 1 FROM courses
      WHERE id = course_id AND created_by = auth.uid()
    )
  );

-- lessons
ALTER TABLE lessons ENABLE ROW LEVEL SECURITY;
CREATE POLICY "lessons_select_when_course_accessible" ON lessons
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      WHERE m.id = module_id
        AND (c.visibility = 'public' OR c.created_by = auth.uid())
    )
  );
CREATE POLICY "lessons_modify_owner_course" ON lessons
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      WHERE m.id = module_id AND c.created_by = auth.uid()
    )
  ) WITH CHECK (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      WHERE m.id = module_id AND c.created_by = auth.uid()
    )
  );

-- enrollments
ALTER TABLE enrollments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "enrollments_select_user_or_course_owner" ON enrollments
  FOR SELECT USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses WHERE id = course_id AND created_by = auth.uid()
    )
  );
CREATE POLICY "enrollments_insert_user_own" ON enrollments
  FOR INSERT WITH CHECK (user_id = auth.uid());
CREATE POLICY "enrollments_modify_user_or_course_owner" ON enrollments
  FOR UPDATE USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses WHERE id = course_id AND created_by = auth.uid()
    )
  ) WITH CHECK (
    user_id = auth.uid()
  );
CREATE POLICY "enrollments_delete_owner" ON enrollments
  FOR DELETE USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses WHERE id = course_id AND created_by = auth.uid()
    )
  );

-- lesson_progress
ALTER TABLE lesson_progress ENABLE ROW LEVEL SECURITY;
CREATE POLICY "lesson_progress_select_user_or_course_owner" ON lesson_progress
  FOR SELECT USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND c.created_by = auth.uid()
    )
  );
CREATE POLICY "lesson_progress_insert_user_own" ON lesson_progress
  FOR INSERT WITH CHECK (user_id = auth.uid());
CREATE POLICY "lesson_progress_modify_user_or_course_owner" ON lesson_progress
  FOR UPDATE USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND c.created_by = auth.uid()
    )
  ) WITH CHECK (user_id = auth.uid());
CREATE POLICY "lesson_progress_delete_user_or_course_owner" ON lesson_progress
  FOR DELETE USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND c.created_by = auth.uid()
    )
  );

-- quizzes
ALTER TABLE quizzes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "quizzes_select_when_lesson_accessible" ON quizzes
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND (c.visibility = 'public' OR c.created_by = auth.uid())
    )
  );
CREATE POLICY "quizzes_modify_owner_course" ON quizzes
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND c.created_by = auth.uid()
    )
  ) WITH CHECK (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND c.created_by = auth.uid()
    )
  );

-- quiz_questions
ALTER TABLE quiz_questions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "quiz_questions_select_when_quiz_accessible" ON quiz_questions
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      JOIN quizzes q ON q.lesson_id = l.id
      WHERE q.id = quiz_id AND (c.visibility = 'public' OR c.created_by = auth.uid())
    )
  );
CREATE POLICY "quiz_questions_modify_owner_course" ON quiz_questions
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      JOIN quizzes q ON q.lesson_id = l.id
      WHERE q.id = quiz_id AND c.created_by = auth.uid()
    )
  ) WITH CHECK (
    EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      JOIN quizzes q ON q.lesson_id = l.id
      WHERE q.id = quiz_id AND c.created_by = auth.uid()
    )
  );

-- course_assignments
ALTER TABLE course_assignments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "course_assignments_select_student_or_coach" ON course_assignments
  FOR SELECT USING (
    student_id = auth.uid() OR coach_id = auth.uid()
  );
CREATE POLICY "course_assignments_insert_coach_own" ON course_assignments
  FOR INSERT WITH CHECK (coach_id = auth.uid());
CREATE POLICY "course_assignments_modify_participant" ON course_assignments
  FOR UPDATE USING (student_id = auth.uid() OR coach_id = auth.uid()) WITH CHECK (coach_id = auth.uid());
CREATE POLICY "course_assignments_delete_coach" ON course_assignments
  FOR DELETE USING (coach_id = auth.uid());

-- lesson_notes
ALTER TABLE lesson_notes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "lesson_notes_select_user_or_course_owner" ON lesson_notes
  FOR SELECT USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND c.created_by = auth.uid()
    )
  );
CREATE POLICY "lesson_notes_insert_user_own" ON lesson_notes
  FOR INSERT WITH CHECK (user_id = auth.uid());
CREATE POLICY "lesson_notes_modify_owner_or_course_owner" ON lesson_notes
  FOR UPDATE USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND c.created_by = auth.uid()
    )
  ) WITH CHECK (user_id = auth.uid());
CREATE POLICY "lesson_notes_delete_owner_or_course_owner" ON lesson_notes
  FOR DELETE USING (
    user_id = auth.uid()
    OR EXISTS (
      SELECT 1 FROM courses c
      JOIN modules m ON m.course_id = c.id
      JOIN lessons l ON l.module_id = m.id
      WHERE l.id = lesson_id AND c.created_by = auth.uid()
    )
  );

-- ============================================================================
-- ИТОГОВОЕ ЗАДАНИЕ ПО БАЗАМ ДАННЫХ (PostgreSQL)
-- Тема: Учёт студентов, преподавателей, предметов и оценок в учебном заведении
-- ============================================================================

-- Очистка схемы для повторного запуска скрипта
DROP VIEW IF EXISTS v_student_transcript;
DROP TABLE IF EXISTS subject_deletion_audit CASCADE;
DROP TABLE IF EXISTS grades CASCADE;
DROP TABLE IF EXISTS enrollments CASCADE;
DROP TABLE IF EXISTS course_offerings CASCADE;
DROP TABLE IF EXISTS subjects CASCADE;
DROP TABLE IF EXISTS semesters CASCADE;
DROP TABLE IF EXISTS teachers CASCADE;
DROP TABLE IF EXISTS students CASCADE;
DROP TABLE IF EXISTS subject_categories CASCADE;
DROP TABLE IF EXISTS departments CASCADE;
DROP TABLE IF EXISTS study_groups CASCADE;

-- ============================================================================
-- БЛОК 1. DDL: СОЗДАНИЕ ТАБЛИЦ, ОГРАНИЧЕНИЙ, ИНДЕКСОВ, ТРИГГЕРОВ И VIEW
-- ============================================================================

CREATE TABLE study_groups (
    group_id       INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    group_code     VARCHAR(20)  NOT NULL UNIQUE,
    program_name   VARCHAR(150) NOT NULL,
    admission_year INT          NOT NULL CHECK (admission_year BETWEEN 2000 AND 2100)
);

CREATE TABLE departments (
    department_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          VARCHAR(150) NOT NULL UNIQUE,
    office_room   VARCHAR(30)
);

CREATE TABLE subject_categories (
    category_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE semesters (
    semester_id   INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    academic_year VARCHAR(9) NOT NULL CHECK (academic_year ~ '^[0-9]{4}/[0-9]{4}$'),
    term_number   SMALLINT   NOT NULL CHECK (term_number IN (1, 2)),
    start_date    DATE       NOT NULL,
    end_date      DATE       NOT NULL,
    is_current    BOOLEAN    NOT NULL DEFAULT FALSE,
    CONSTRAINT chk_semester_dates CHECK (end_date > start_date),
    CONSTRAINT uq_semester_period UNIQUE (academic_year, term_number)
);

-- Гарантия: одновременно может быть только один текущий семестр
CREATE UNIQUE INDEX uq_semesters_single_current
    ON semesters (is_current)
    WHERE is_current = TRUE;

CREATE TABLE students (
    student_id      INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    last_name       VARCHAR(80)  NOT NULL,
    first_name      VARCHAR(80)  NOT NULL,
    middle_name     VARCHAR(80),
    birth_date      DATE         NOT NULL,
    email           VARCHAR(120) NOT NULL UNIQUE,
    phone           VARCHAR(25)  NOT NULL,
    enrollment_date DATE         NOT NULL DEFAULT CURRENT_DATE,
    group_id        INT          NOT NULL REFERENCES study_groups(group_id) ON DELETE RESTRICT,
    CONSTRAINT chk_student_email CHECK (email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'),
    CONSTRAINT chk_student_phone CHECK (phone ~ '^\+?[0-9\-\(\) ]{10,20}$'),
    CONSTRAINT chk_student_age   CHECK (birth_date <= enrollment_date - INTERVAL '14 years')
);

CREATE TABLE teachers (
    teacher_id      INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    last_name       VARCHAR(80)  NOT NULL,
    first_name      VARCHAR(80)  NOT NULL,
    middle_name     VARCHAR(80),
    birth_date      DATE         NOT NULL CHECK (birth_date >= DATE '1920-01-01'),
    email           VARCHAR(120) NOT NULL UNIQUE,
    phone           VARCHAR(25)  NOT NULL,
    academic_degree VARCHAR(100),
    hire_date       DATE         NOT NULL DEFAULT CURRENT_DATE,
    department_id   INT          NOT NULL REFERENCES departments(department_id) ON DELETE RESTRICT,
    CONSTRAINT chk_teacher_email CHECK (email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'),
    CONSTRAINT chk_teacher_phone CHECK (phone ~ '^\+?[0-9\-\(\) ]{10,20}$'),
    CONSTRAINT chk_teacher_age   CHECK (birth_date <= hire_date - INTERVAL '20 years')
);

CREATE TABLE subjects (
    subject_id  INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code        VARCHAR(20)  NOT NULL UNIQUE,
    name        VARCHAR(150) NOT NULL UNIQUE,
    category_id INT          NOT NULL REFERENCES subject_categories(category_id) ON DELETE RESTRICT,
    credits     SMALLINT     NOT NULL CHECK (credits BETWEEN 1 AND 15),
    hours       SMALLINT     NOT NULL CHECK (hours BETWEEN 10 AND 500)
);

CREATE TABLE course_offerings (
    offering_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subject_id  INT NOT NULL REFERENCES subjects(subject_id)   ON DELETE CASCADE,
    teacher_id  INT NOT NULL REFERENCES teachers(teacher_id)   ON DELETE RESTRICT,
    semester_id INT NOT NULL REFERENCES semesters(semester_id) ON DELETE RESTRICT,
    CONSTRAINT uq_course_offering UNIQUE (subject_id, teacher_id, semester_id)
);

CREATE TABLE enrollments (
    enrollment_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    student_id    INT  NOT NULL REFERENCES students(student_id)         ON DELETE CASCADE,
    offering_id   INT  NOT NULL REFERENCES course_offerings(offering_id) ON DELETE CASCADE,
    enrolled_at   DATE NOT NULL DEFAULT CURRENT_DATE,
    CONSTRAINT uq_student_offering UNIQUE (student_id, offering_id)
);

CREATE TABLE grades (
    grade_id        INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    student_id      INT         NOT NULL REFERENCES students(student_id)         ON DELETE CASCADE,
    offering_id     INT         NOT NULL REFERENCES course_offerings(offering_id) ON DELETE CASCADE,
    assessment_type VARCHAR(30) NOT NULL CHECK (
        assessment_type IN ('Экзамен', 'Зачёт', 'Контрольная работа', 'Курсовая работа')
    ),
    grade_value     SMALLINT    NOT NULL CHECK (grade_value BETWEEN 1 AND 5),
    grade_date      DATE        NOT NULL DEFAULT CURRENT_DATE,
    comment         TEXT,
    -- Защита от дублирования одинаковой оценки в один день (пересдача в другую дату допускается)
    CONSTRAINT uq_grade_entry UNIQUE (student_id, offering_id, assessment_type, grade_date)
);

-- Таблица аудита удаляемых дисциплин (дополнительный функционал)
CREATE TABLE subject_deletion_audit (
    audit_id              INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subject_code          VARCHAR(20)  NOT NULL,
    subject_name          VARCHAR(150) NOT NULL,
    affected_grades_count INT          NOT NULL,
    deleted_at            TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Индексы для ускорения аналитических запросов
CREATE INDEX idx_students_group       ON students(group_id);
CREATE INDEX idx_offerings_subject    ON course_offerings(subject_id);
CREATE INDEX idx_offerings_teacher    ON course_offerings(teacher_id);
CREATE INDEX idx_offerings_semester   ON course_offerings(semester_id);
CREATE INDEX idx_enrollments_offering ON enrollments(offering_id);
CREATE INDEX idx_grades_student       ON grades(student_id);
CREATE INDEX idx_grades_offering      ON grades(offering_id);

-- Триггер 1: Проверка записи студента на курс и корректности даты оценки
CREATE OR REPLACE FUNCTION fn_check_grade_integrity()
RETURNS TRIGGER AS $$
DECLARE
    v_enrolled   BOOLEAN;
    v_sem_start  DATE;
BEGIN
    SELECT EXISTS (
        SELECT 1
        FROM enrollments e
        WHERE e.student_id = NEW.student_id
          AND e.offering_id = NEW.offering_id
    ) INTO v_enrolled;

    IF NOT v_enrolled THEN
        RAISE EXCEPTION 'Студент (ID=%) не записан на курс (offering_id=%)',
            NEW.student_id, NEW.offering_id;
    END IF;

    SELECT sem.start_date
    INTO v_sem_start
    FROM course_offerings co
    JOIN semesters sem ON sem.semester_id = co.semester_id
    WHERE co.offering_id = NEW.offering_id;

    IF NEW.grade_date < v_sem_start THEN
        RAISE EXCEPTION 'Дата оценки (%) не может быть раньше начала семестра (%)',
            NEW.grade_date, v_sem_start;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_check_grade_integrity
BEFORE INSERT OR UPDATE ON grades
FOR EACH ROW
EXECUTE FUNCTION fn_check_grade_integrity();

-- Триггер 2: Аудит при удалении дисциплины (сохраняет статистику до каскадного удаления)
CREATE OR REPLACE FUNCTION fn_archive_deleted_subject()
RETURNS TRIGGER AS $$
DECLARE
    v_grades_cnt INT;
BEGIN
    SELECT COUNT(*)
    INTO v_grades_cnt
    FROM grades g
    JOIN course_offerings co ON co.offering_id = g.offering_id
    WHERE co.subject_id = OLD.subject_id;

    INSERT INTO subject_deletion_audit (subject_code, subject_name, affected_grades_count)
    VALUES (OLD.code, OLD.name, v_grades_cnt);

    RETURN OLD;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_archive_deleted_subject
BEFORE DELETE ON subjects
FOR EACH ROW
EXECUTE FUNCTION fn_archive_deleted_subject();

-- Представление (VIEW): сводная ведомость успеваемости
CREATE VIEW v_student_transcript AS
SELECT
    s.student_id,
    CONCAT_WS(' ', s.last_name, s.first_name, s.middle_name) AS student_full_name,
    sg.group_code,
    sem.academic_year,
    sem.term_number,
    subj.name                                                AS subject_name,
    sc.name                                                  AS category_name,
    CONCAT_WS(' ', t.last_name, t.first_name, t.middle_name) AS teacher_full_name,
    g.assessment_type,
    g.grade_value,
    g.grade_date
FROM grades g
JOIN students s            ON s.student_id = g.student_id
JOIN study_groups sg       ON sg.group_id = s.group_id
JOIN course_offerings co   ON co.offering_id = g.offering_id
JOIN subjects subj         ON subj.subject_id = co.subject_id
JOIN subject_categories sc ON sc.category_id = subj.category_id
JOIN teachers t            ON t.teacher_id = co.teacher_id
JOIN semesters sem         ON sem.semester_id = co.semester_id;

-- ============================================================================
-- БЛОК 2. НАПОЛНЕНИЕ ТЕСТОВЫМИ ДАННЫМИ
-- ============================================================================

INSERT INTO study_groups (group_code, program_name, admission_year) VALUES
    ('БПИ-241', 'Программная инженерия', 2024),
    ('БПИ-242', 'Программная инженерия', 2024),
    ('БПИ-251', 'Прикладная математика и информатика', 2025);

INSERT INTO departments (name, office_room) VALUES
    ('Кафедра высшей математики', 'Ауд. 305'),
    ('Кафедра программной инженерии', 'Ауд. 412'),
    ('Кафедра гуманитарных наук', 'Ауд. 208');

INSERT INTO subject_categories (name) VALUES
    ('Математические'),
    ('Гуманитарные'),
    ('Технические');

INSERT INTO semesters (academic_year, term_number, start_date, end_date, is_current) VALUES
    ('2024/2025', 1, '2024-09-01', '2025-01-31', FALSE),
    ('2024/2025', 2, '2025-02-01', '2025-06-30', FALSE),
    ('2025/2026', 1, '2025-09-01', '2026-01-31', FALSE),
    ('2025/2026', 2, '2026-02-01', '2026-06-30', FALSE),
    ('2026/2027', 1, '2026-09-01', '2027-01-31', TRUE);

INSERT INTO teachers (last_name, first_name, middle_name, birth_date, email, phone, academic_degree, hire_date, department_id) VALUES
    ('Иванов',  'Сергей',  'Петрович',  '1978-04-12', 's.ivanov@hse.ru',  '+7-916-100-01-01', 'Доктор физ.-мат. наук', '2012-09-01', 1),
    ('Петрова', 'Елена',   'Викторовна','1985-08-23', 'e.petrova@hse.ru', '+7-916-100-02-02', 'Кандидат техн. наук',   '2016-09-01', 2),
    ('Сидоров', 'Дмитрий', 'Олегович',  '1980-11-05', 'd.sidorov@hse.ru', '+7-916-100-03-03', 'Кандидат ист. наук',    '2014-09-01', 3),
    ('Волкова', 'Анна',    'Сергеевна', '1990-02-19', 'a.volkova@hse.ru', '+7-916-100-04-04', 'Кандидат физ.-мат. наук','2020-09-01', 1);

INSERT INTO students (last_name, first_name, middle_name, birth_date, email, phone, enrollment_date, group_id) VALUES
    ('Смирнов',   'Алексей',   'Игоревич',  '2006-03-15', 'a.smirnov@edu.hse.ru',   '+7-999-201-01-01', '2024-09-01', 1),
    ('Кузнецова', 'Мария',     'Андреевна', '2006-07-22', 'm.kuznetsova@edu.hse.ru','+7-999-201-02-02', '2024-09-01', 1),
    ('Попов',     'Никита',    'Дмитриевич','2006-01-10', 'n.popov@edu.hse.ru',     '+7-999-201-03-03', '2024-09-01', 2),
    ('Соколова',  'Дарья',     'Алексеевна','2006-09-30', 'd.sokolova@edu.hse.ru',  '+7-999-201-04-04', '2024-09-01', 2),
    ('Морозов',   'Артём',     'Сергеевич', '2005-12-04', 'a.morozov@edu.hse.ru',   '+7-999-201-05-05', '2024-09-01', 2),
    ('Новикова',  'Елизавета', 'Павловна',  '2007-05-18', 'e.novikova@edu.hse.ru',  '+7-999-201-06-06', '2025-09-01', 3);

INSERT INTO subjects (code, name, category_id, credits, hours) VALUES
    ('MATH-101', 'Математический анализ',        1, 6, 216),
    ('MATH-102', 'Линейная алгебра',             1, 5, 180),
    ('MATH-201', 'Теория вероятностей',          1, 5, 180),
    ('MATH-202', 'Дискретная математика',        1, 4, 144),
    ('HUM-101',  'История России',               2, 3, 108),
    ('HUM-102',  'Философия',                    2, 3, 108),
    ('CS-101',   'Базы данных',                  3, 5, 180),
    ('OLD-001',  'Архитектура устаревших ЭВМ',   3, 2,  72);

-- Запуски курсов (Преподаватель 1 ведёт 4 разных предмета за последний год: семестры 3, 4, 5)
INSERT INTO course_offerings (subject_id, teacher_id, semester_id) VALUES
    (1, 1, 1), -- offering 1: Матан, Иванов, 2024/2025-1
    (5, 3, 1), -- offering 2: История, Сидоров, 2024/2025-1
    (2, 1, 3), -- offering 3: Линал, Иванов, 2025/2026-1
    (7, 2, 3), -- offering 4: БД, Петрова, 2025/2026-1
    (6, 3, 4), -- offering 5: Философия, Сидоров, 2025/2026-2
    (3, 1, 4), -- offering 6: Тервер, Иванов, 2025/2026-2
    (4, 1, 5), -- offering 7: Дискретная мат., Иванов, 2026/2027-1 (текущий)
    (1, 1, 5), -- offering 8: Матан, Иванов, 2026/2027-1 (текущий)
    (3, 4, 5), -- offering 9: Тервер, Волкова, 2026/2027-1 (текущий)
    (6, 3, 5), -- offering 10: Философия, Сидоров, 2026/2027-1 (текущий)
    (8, 2, 4); -- offering 11: Устаревший курс, Петрова, 2025/2026-2

-- Запись студентов на курсы
INSERT INTO enrollments (student_id, offering_id, enrolled_at) VALUES
    -- Студент 1 (Смирнов, БПИ-241)
    (1, 1, '2024-09-02'), (1, 2, '2024-09-02'), (1, 3, '2025-09-02'),
    (1, 4, '2025-09-02'), (1, 5, '2026-02-02'), (1, 6, '2026-02-02'), (1, 7, '2026-09-02'),
    -- Студент 2 (Кузнецова, БПИ-241 — круглая отличница по экзаменам)
    (2, 1, '2024-09-02'), (2, 2, '2024-09-02'), (2, 3, '2025-09-02'),
    (2, 4, '2025-09-02'), (2, 5, '2026-02-02'), (2, 7, '2026-09-02'),
    -- Студент 3 (Попов, БПИ-242)
    (3, 1, '2024-09-02'), (3, 2, '2024-09-02'), (3, 4, '2025-09-02'),
    (3, 9, '2026-09-02'), (3, 10, '2026-09-02'), (3, 11, '2026-02-02'),
    -- Студент 4 (Соколова, БПИ-242)
    (4, 1, '2024-09-02'), (4, 4, '2025-09-02'), (4, 9, '2026-09-02'),
    -- Студент 5 (Морозов, БПИ-242)
    (5, 2, '2024-09-02'), (5, 9, '2026-09-02'), (5, 10, '2026-09-02'),
    -- Студент 6 (Новикова, БПИ-251)
    (6, 8, '2026-09-02'), (6, 9, '2026-09-02');

-- Оценки
INSERT INTO grades (student_id, offering_id, assessment_type, grade_value, grade_date) VALUES
    -- Смирнов: математика > 4 (4.75), гуманитарные < 3 (2.50)
    (1, 1, 'Экзамен',            5, '2025-01-20'),
    (1, 2, 'Экзамен',            2, '2025-01-22'),
    (1, 3, 'Экзамен',            5, '2026-01-18'),
    (1, 4, 'Экзамен',            4, '2026-01-25'),
    (1, 5, 'Экзамен',            3, '2026-06-15'),
    (1, 6, 'Экзамен',            4, '2026-06-20'),
    (1, 7, 'Контрольная работа', 5, '2026-11-10'),
    -- Кузнецова: все экзамены на 5
    (2, 1, 'Экзамен', 5, '2025-01-20'),
    (2, 2, 'Экзамен', 5, '2025-01-22'),
    (2, 3, 'Экзамен', 5, '2026-01-18'),
    (2, 4, 'Экзамен', 5, '2026-01-25'),
    (2, 5, 'Экзамен', 5, '2026-06-15'),
    (2, 7, 'Экзамен', 5, '2026-12-01'),
    -- Попов
    (3, 1,  'Экзамен',            3, '2025-01-20'),
    (3, 2,  'Экзамен',            4, '2025-01-22'),
    (3, 4,  'Экзамен',            3, '2026-01-25'),
    (3, 9,  'Контрольная работа', 2, '2026-11-12'),
    (3, 10, 'Контрольная работа', 2, '2026-11-15'),
    (3, 11, 'Зачёт',              4, '2026-06-10'),
    -- Соколова
    (4, 1, 'Экзамен',            4, '2025-01-20'),
    (4, 4, 'Экзамен',            4, '2026-01-25'),
    (4, 9, 'Контрольная работа', 2, '2026-11-12'),
    -- Морозов
    (5, 2,  'Экзамен',            4, '2025-01-22'),
    (5, 9,  'Контрольная работа', 2, '2026-11-12'),
    (5, 10, 'Контрольная работа', 4, '2026-11-15'),
    -- Новикова
    (6, 8, 'Контрольная работа', 5, '2026-11-05');

-- ============================================================================
-- БЛОК 3. ВСЕ 14 ЗАПРОСОВ ПО КРИТЕРИЯМ ЗАДАНИЯ
-- ============================================================================

-- 1. Список студентов по определённому предмету (например, «Математический анализ»)
SELECT DISTINCT
    s.student_id,
    CONCAT_WS(' ', s.last_name, s.first_name, s.middle_name) AS student_name,
    sg.group_code,
    s.email
FROM students s
JOIN study_groups sg     ON sg.group_id = s.group_id
JOIN enrollments e       ON e.student_id = s.student_id
JOIN course_offerings co ON co.offering_id = e.offering_id
JOIN subjects subj       ON subj.subject_id = co.subject_id
WHERE subj.name = 'Математический анализ'
ORDER BY sg.group_code, student_name;

-- 2. Список предметов, которые преподаёт конкретный преподаватель (Иванов Сергей Петрович)
SELECT DISTINCT
    subj.code,
    subj.name AS subject_name,
    sc.name   AS category,
    subj.credits,
    subj.hours
FROM subjects subj
JOIN subject_categories sc ON sc.category_id = subj.category_id
JOIN course_offerings co   ON co.subject_id = subj.subject_id
JOIN teachers t            ON t.teacher_id = co.teacher_id
WHERE t.last_name = 'Иванов'
  AND t.first_name = 'Сергей'
ORDER BY subj.name;

-- 3. Средний балл студента по всем предметам
SELECT
    s.student_id,
    CONCAT_WS(' ', s.last_name, s.first_name, s.middle_name) AS student_name,
    sg.group_code,
    COUNT(g.grade_id)             AS grades_count,
    ROUND(AVG(g.grade_value), 2)  AS avg_grade
FROM students s
JOIN study_groups sg ON sg.group_id = s.group_id
LEFT JOIN grades g   ON g.student_id = s.student_id
GROUP BY s.student_id, student_name, sg.group_code
ORDER BY avg_grade DESC NULLS LAST;

-- 4. Рейтинг преподавателей по средней оценке студентов
SELECT
    DENSE_RANK() OVER (ORDER BY AVG(g.grade_value) DESC)     AS rank_position,
    t.teacher_id,
    CONCAT_WS(' ', t.last_name, t.first_name, t.middle_name) AS teacher_name,
    d.name                                                   AS department,
    COUNT(g.grade_id)                                        AS total_grades,
    ROUND(AVG(g.grade_value), 2)                             AS avg_student_grade
FROM teachers t
JOIN departments d       ON d.department_id = t.department_id
JOIN course_offerings co ON co.teacher_id = t.teacher_id
JOIN grades g            ON g.offering_id = co.offering_id
GROUP BY t.teacher_id, teacher_name, d.name
ORDER BY rank_position, teacher_name;

-- 5. Преподаватели, которые преподавали более 3 предметов за последний год
SELECT
    t.teacher_id,
    CONCAT_WS(' ', t.last_name, t.first_name, t.middle_name) AS teacher_name,
    COUNT(DISTINCT co.subject_id)                            AS subjects_last_year
FROM teachers t
JOIN course_offerings co ON co.teacher_id = t.teacher_id
JOIN semesters sem       ON sem.semester_id = co.semester_id
WHERE sem.end_date >= CURRENT_DATE - INTERVAL '1 year'
GROUP BY t.teacher_id, teacher_name
HAVING COUNT(DISTINCT co.subject_id) > 3
ORDER BY subjects_last_year DESC;

-- 6. Студенты со средним баллом выше 4 по математическим предметам и ниже 3 по гуманитарным
SELECT
    s.student_id,
    CONCAT_WS(' ', s.last_name, s.first_name, s.middle_name) AS student_name,
    sg.group_code,
    ROUND(AVG(g.grade_value) FILTER (WHERE sc.name = 'Математические'), 2) AS math_avg,
    ROUND(AVG(g.grade_value) FILTER (WHERE sc.name = 'Гуманитарные'), 2)   AS hum_avg
FROM students s
JOIN study_groups sg       ON sg.group_id = s.group_id
JOIN grades g              ON g.student_id = s.student_id
JOIN course_offerings co   ON co.offering_id = g.offering_id
JOIN subjects subj         ON subj.subject_id = co.subject_id
JOIN subject_categories sc ON sc.category_id = subj.category_id
GROUP BY s.student_id, student_name, sg.group_code
HAVING AVG(g.grade_value) FILTER (WHERE sc.name = 'Математические') > 4
   AND AVG(g.grade_value) FILTER (WHERE sc.name = 'Гуманитарные') < 3;

-- 7. Предметы с наибольшим количеством двоек в текущем семестре (с учётом возможных ничьих)
WITH current_twos AS (
    SELECT
        subj.subject_id,
        subj.name         AS subject_name,
        COUNT(g.grade_id) AS twos_count,
        DENSE_RANK() OVER (ORDER BY COUNT(g.grade_id) DESC) AS rnk
    FROM subjects subj
    JOIN course_offerings co ON co.subject_id = subj.subject_id
    JOIN semesters sem       ON sem.semester_id = co.semester_id
    JOIN grades g            ON g.offering_id = co.offering_id
    WHERE sem.is_current = TRUE
      AND g.grade_value = 2
    GROUP BY subj.subject_id, subj.name
)
SELECT subject_id, subject_name, twos_count
FROM current_twos
WHERE rnk = 1;

-- 8. Студенты, получившие высший балл (5) по всем своим экзаменам, и преподаватели этих предметов
WITH straight_a_students AS (
    SELECT g.student_id
    FROM grades g
    WHERE g.assessment_type = 'Экзамен'
    GROUP BY g.student_id
    HAVING MIN(g.grade_value) = 5
)
SELECT
    CONCAT_WS(' ', s.last_name, s.first_name, s.middle_name) AS student_name,
    subj.name                                                AS subject_name,
    CONCAT_WS(' ', t.last_name, t.first_name, t.middle_name) AS teacher_name,
    g.grade_value,
    g.grade_date
FROM straight_a_students sa
JOIN students s          ON s.student_id = sa.student_id
JOIN grades g            ON g.student_id = s.student_id
JOIN course_offerings co ON co.offering_id = g.offering_id
JOIN subjects subj       ON subj.subject_id = co.subject_id
JOIN teachers t          ON t.teacher_id = co.teacher_id
WHERE g.assessment_type = 'Экзамен'
ORDER BY student_name, g.grade_date;

-- 9. Изменение среднего балла студента по годам обучения
WITH yearly_gpa AS (
    SELECT
        s.student_id,
        CONCAT_WS(' ', s.last_name, s.first_name, s.middle_name) AS student_name,
        sem.academic_year,
        (CAST(LEFT(sem.academic_year, 4) AS INT) - sg.admission_year + 1) AS study_year,
        ROUND(AVG(g.grade_value), 2) AS avg_grade
    FROM students s
    JOIN study_groups sg     ON sg.group_id = s.group_id
    JOIN grades g            ON g.student_id = s.student_id
    JOIN course_offerings co ON co.offering_id = g.offering_id
    JOIN semesters sem       ON sem.semester_id = co.semester_id
    GROUP BY s.student_id, student_name, sem.academic_year, sg.admission_year
)
SELECT
    student_id,
    student_name,
    academic_year,
    study_year,
    avg_grade,
    ROUND(
        avg_grade - LAG(avg_grade) OVER (PARTITION BY student_id ORDER BY academic_year),
        2
    ) AS gpa_change_from_prev_year
FROM yearly_gpa
ORDER BY student_id, academic_year;

-- 10. Группы со средним баллом выше, чем у других групп по аналогичным предметам
WITH group_subject_stats AS (
    SELECT
        subj.subject_id,
        subj.name                    AS subject_name,
        sg.group_code,
        COUNT(g.grade_id)            AS grades_count,
        ROUND(AVG(g.grade_value), 2) AS group_avg
    FROM grades g
    JOIN students s          ON s.student_id = g.student_id
    JOIN study_groups sg     ON sg.group_id = s.group_id
    JOIN course_offerings co ON co.offering_id = g.offering_id
    JOIN subjects subj       ON subj.subject_id = co.subject_id
    GROUP BY subj.subject_id, subj.name, sg.group_code
),
compared_groups AS (
    SELECT
        subject_name,
        group_code,
        grades_count,
        group_avg,
        ROUND(AVG(group_avg) OVER (PARTITION BY subject_id), 2) AS subject_overall_avg,
        COUNT(*) OVER (PARTITION BY subject_id)                 AS groups_compared
    FROM group_subject_stats
)
SELECT
    subject_name,
    group_code,
    group_avg,
    subject_overall_avg,
    ROUND(group_avg - subject_overall_avg, 2) AS delta_above_avg
FROM compared_groups
WHERE groups_compared > 1
  AND group_avg > subject_overall_avg
ORDER BY subject_name, delta_above_avg DESC;

-- 11. Вставка записи о новом студенте с личной информацией
INSERT INTO students (
    last_name, first_name, middle_name,
    birth_date, email, phone, enrollment_date, group_id
)
VALUES (
    'Лебедев', 'Максим', 'Владимирович',
    '2007-04-11', 'm.lebedev@edu.hse.ru', '+7-999-333-44-55', '2025-09-01',
    (SELECT group_id FROM study_groups WHERE group_code = 'БПИ-251')
)
RETURNING student_id, last_name, first_name, email;

-- 12. Обновление контактной информации преподавателя (по ID или по ФИО)
-- Вариант А: обновление по идентификатору
UPDATE teachers
SET email = 'sergey.ivanov@hse.ru',
    phone = '+7-916-555-01-99'
WHERE teacher_id = 1
RETURNING teacher_id, last_name, email, phone;

-- Вариант Б: обновление по ФИО
UPDATE teachers
SET phone = '+7-916-555-02-88'
WHERE last_name = 'Петрова'
  AND first_name = 'Елена'
  AND middle_name = 'Викторовна'
RETURNING teacher_id, last_name, email, phone;

-- 13. Удаление предмета, который больше не преподаётся, с учётом зависимостей
-- Зависимые записи в course_offerings, enrollments и grades удаляются каскадно (ON DELETE CASCADE),
-- а триггер trg_archive_deleted_subject предварительно сохраняет информацию в subject_deletion_audit.
BEGIN;
    DELETE FROM subjects
    WHERE code = 'OLD-001'
    RETURNING subject_id, code, name;
COMMIT;

-- Проверка журнала аудита после удаления:
SELECT * FROM subject_deletion_audit;

-- 14. Вставка новой оценки студенту по определённому предмету с указанием даты, преподавателя и оценки
INSERT INTO grades (student_id, offering_id, assessment_type, grade_value, grade_date, comment)
SELECT
    s.student_id,
    co.offering_id,
    'Экзамен',
    5,
    DATE '2026-12-08',
    'Отличная защита билета'
FROM students s
JOIN course_offerings co ON TRUE
JOIN subjects subj       ON subj.subject_id = co.subject_id
JOIN teachers t          ON t.teacher_id = co.teacher_id
JOIN semesters sem       ON sem.semester_id = co.semester_id
WHERE s.email = 'e.novikova@edu.hse.ru'
  AND subj.name = 'Теория вероятностей'
  AND t.last_name = 'Волкова'
  AND sem.is_current = TRUE
RETURNING grade_id, student_id, offering_id, grade_value, grade_date;

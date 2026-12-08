# Итоговое задание по базам данных (PostgreSQL)

Проект представляет собой реляционную базу данных для учёта студентов, преподавателей, учебных дисциплин, курсов и оценок в учебном заведении.

Полный исполняемый SQL-скрипт (DDL, триггеры, индексы, представление, тестовые данные и все запросы) находится в файле [`database_project.sql`](./database_project.sql).

---

## 1. Архитектура и нормализация данных

Схема базы данных приведена к **третьей нормальной форме (3НФ)**:
* **1НФ:** все атрибуты атомарны (ФИО разделено на `last_name`, `first_name`, `middle_name`, отсутствуют повторяющиеся группы и списки значений в одной ячейке).
* **2НФ:** все неключевые атрибуты полностью зависят от первичного ключа; связи «многие ко многим» между студентами, преподавателями и дисциплинами вынесены в отдельные сущности `course_offerings` и `enrollments`.
* **3НФ:** устранены транзитивные зависимости — учебные группы (`study_groups`), кафедры (`departments`), категории дисциплин (`subject_categories`) и семестры (`semesters`) вынесены в отдельные таблицы-справочники.

---

## 2. ER-диаграмма базы данных

```mermaid
erDiagram
    study_groups ||--o{ students : "содержит"
    departments ||--o{ teachers : "включает"
    subject_categories ||--o{ subjects : "классифицирует"
    subjects ||--o{ course_offerings : "реализуется"
    teachers ||--o{ course_offerings : "ведёт"
    semesters ||--o{ course_offerings : "проходит в"
    students ||--o{ enrollments : "записан"
    course_offerings ||--o{ enrollments : "содержит"
    students ||--o{ grades : "получает"
    course_offerings ||--o{ grades : "оценивается"

    study_groups {
        int group_id PK
        varchar group_code UK
        varchar program_name
        int admission_year
    }
    departments {
        int department_id PK
        varchar name UK
        varchar office_room
    }
    subject_categories {
        int category_id PK
        varchar name UK
    }
    semesters {
        int semester_id PK
        varchar academic_year
        smallint term_number
        date start_date
        date end_date
        boolean is_current
    }
    students {
        int student_id PK
        varchar last_name
        varchar first_name
        varchar middle_name
        date birth_date
        varchar email UK
        varchar phone
        date enrollment_date
        int group_id FK
    }
    teachers {
        int teacher_id PK
        varchar last_name
        varchar first_name
        varchar middle_name
        date birth_date
        varchar email UK
        varchar phone
        varchar academic_degree
        date hire_date
        int department_id FK
    }
    subjects {
        int subject_id PK
        varchar code UK
        varchar name UK
        int category_id FK
        smallint credits
        smallint hours
    }
    course_offerings {
        int offering_id PK
        int subject_id FK
        int teacher_id FK
        int semester_id FK
    }
    enrollments {
        int enrollment_id PK
        int student_id FK
        int offering_id FK
        date enrolled_at
    }
    grades {
        int grade_id PK
        int student_id FK
        int offering_id FK
        varchar assessment_type
        smallint grade_value
        date grade_date
        text comment
    }
    subject_deletion_audit {
        int audit_id PK
        varchar subject_code
        varchar subject_name
        int affected_grades_count
        timestamp deleted_at
    }
```

---

## 3. Описание таблиц и атрибутов

### 3.1. `study_groups` — Учебные группы
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `group_id` | `INT` | `PK`, `IDENTITY` | Уникальный идентификатор группы |
| `group_code` | `VARCHAR(20)` | `NOT NULL`, `UNIQUE` | Шифр группы (например, `БПИ-241`) |
| `program_name` | `VARCHAR(150)` | `NOT NULL` | Название образовательной программы |
| `admission_year` | `INT` | `NOT NULL`, `CHECK (2000..2100)` | Год набора группы |

### 3.2. `departments` — Кафедры
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `department_id` | `INT` | `PK`, `IDENTITY` | Уникальный идентификатор кафедры |
| `name` | `VARCHAR(150)` | `NOT NULL`, `UNIQUE` | Название кафедры |
| `office_room` | `VARCHAR(30)` | — | Номер кабинета/аудитории |

### 3.3. `subject_categories` — Категории дисциплин
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `category_id` | `INT` | `PK`, `IDENTITY` | Идентификатор категории |
| `name` | `VARCHAR(100)` | `NOT NULL`, `UNIQUE` | Название (Математические, Гуманитарные, Технические) |

### 3.4. `semesters` — Учебные семестры
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `semester_id` | `INT` | `PK`, `IDENTITY` | Идентификатор семестра |
| `academic_year` | `VARCHAR(9)` | `NOT NULL`, формат `YYYY/YYYY` | Учебный год (например, `2026/2027`) |
| `term_number` | `SMALLINT` | `NOT NULL`, `IN (1, 2)` | Номер семестра (осенний — 1, весенний — 2) |
| `start_date` | `DATE` | `NOT NULL` | Дата начала семестра |
| `end_date` | `DATE` | `NOT NULL`, `> start_date` | Дата окончания семестра |
| `is_current` | `BOOLEAN` | `NOT NULL`, частичный `UNIQUE` | Признак текущего активного семестра |

### 3.5. `students` — Студенты
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `student_id` | `INT` | `PK`, `IDENTITY` | Идентификатор студента |
| `last_name` | `VARCHAR(80)` | `NOT NULL` | Фамилия |
| `first_name` | `VARCHAR(80)` | `NOT NULL` | Имя |
| `middle_name` | `VARCHAR(80)` | — | Отчество |
| `birth_date` | `DATE` | `NOT NULL`, возраст ≥ 14 лет к поступлению | Дата рождения |
| `email` | `VARCHAR(120)` | `NOT NULL`, `UNIQUE`, проверка формата | Электронная почта |
| `phone` | `VARCHAR(25)` | `NOT NULL`, проверка формата | Контактный телефон |
| `enrollment_date` | `DATE` | `NOT NULL`, `DEFAULT CURRENT_DATE` | Дата зачисления |
| `group_id` | `INT` | `NOT NULL`, `FK -> study_groups` | Учебная группа студента |

### 3.6. `teachers` — Преподаватели
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `teacher_id` | `INT` | `PK`, `IDENTITY` | Идентификатор преподавателя |
| `last_name` | `VARCHAR(80)` | `NOT NULL` | Фамилия |
| `first_name` | `VARCHAR(80)` | `NOT NULL` | Имя |
| `middle_name` | `VARCHAR(80)` | — | Отчество |
| `birth_date` | `DATE` | `NOT NULL`, возраст ≥ 20 лет к найму | Дата рождения |
| `email` | `VARCHAR(120)` | `NOT NULL`, `UNIQUE`, проверка формата | Электронная почта |
| `phone` | `VARCHAR(25)` | `NOT NULL`, проверка формата | Контактный телефон |
| `academic_degree` | `VARCHAR(100)` | — | Учёная степень |
| `hire_date` | `DATE` | `NOT NULL`, `DEFAULT CURRENT_DATE` | Дата приёма на работу |
| `department_id` | `INT` | `NOT NULL`, `FK -> departments` | Кафедра преподавателя |

### 3.7. `subjects` — Учебные дисциплины
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `subject_id` | `INT` | `PK`, `IDENTITY` | Идентификатор дисциплины |
| `code` | `VARCHAR(20)` | `NOT NULL`, `UNIQUE` | Код дисциплины (например, `MATH-101`) |
| `name` | `VARCHAR(150)` | `NOT NULL`, `UNIQUE` | Наименование предмета |
| `category_id` | `INT` | `NOT NULL`, `FK -> subject_categories` | Профиль/категория предмета |
| `credits` | `SMALLINT` | `NOT NULL`, `CHECK (1..15)` | Зачётные единицы (кредиты) |
| `hours` | `SMALLINT` | `NOT NULL`, `CHECK (10..500)` | Академическая нагрузка в часах |

### 3.8. `course_offerings` — Запуски курсов в семестрах
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `offering_id` | `INT` | `PK`, `IDENTITY` | Идентификатор запуска курса |
| `subject_id` | `INT` | `NOT NULL`, `FK -> subjects (ON DELETE CASCADE)` | Предмет |
| `teacher_id` | `INT` | `NOT NULL`, `FK -> teachers (ON DELETE RESTRICT)` | Преподаватель курса |
| `semester_id` | `INT` | `NOT NULL`, `FK -> semesters (ON DELETE RESTRICT)` | Семестр проведения |

*Составной ключ `UNIQUE (subject_id, teacher_id, semester_id)` предотвращает дублирование курса у одного преподавателя в одном семестре.*

### 3.9. `enrollments` — Запись студентов на курсы
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `enrollment_id` | `INT` | `PK`, `IDENTITY` | Идентификатор записи |
| `student_id` | `INT` | `NOT NULL`, `FK -> students (ON DELETE CASCADE)` | Студент |
| `offering_id` | `INT` | `NOT NULL`, `FK -> course_offerings (ON DELETE CASCADE)` | Курс |
| `enrolled_at` | `DATE` | `NOT NULL`, `DEFAULT CURRENT_DATE` | Дата записи на курс |

*Составной ключ `UNIQUE (student_id, offering_id)` запрещает повторную запись студента на тот же курс.*

### 3.10. `grades` — Журнал оценок
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `grade_id` | `INT` | `PK`, `IDENTITY` | Идентификатор оценки |
| `student_id` | `INT` | `NOT NULL`, `FK -> students (ON DELETE CASCADE)` | Студент |
| `offering_id` | `INT` | `NOT NULL`, `FK -> course_offerings (ON DELETE CASCADE)` | Курс (связывает предмет, преподавателя и семестр) |
| `assessment_type` | `VARCHAR(30)` | `NOT NULL`, `CHECK` по списку | Тип контроля (`Экзамен`, `Зачёт`, `Контрольная работа`, `Курсовая работа`) |
| `grade_value` | `SMALLINT` | `NOT NULL`, `CHECK (1..5)` | Оценка по 5-балльной шкале |
| `grade_date` | `DATE` | `NOT NULL`, `DEFAULT CURRENT_DATE` | Дата выставления оценки |
| `comment` | `TEXT` | — | Комментарий преподавателя |

*Составной ключ `UNIQUE (student_id, offering_id, assessment_type, grade_date)` исключает дублирование оценки за один и тот же контроль в один день, но позволяет фиксировать пересдачу в другую дату.*

### 3.11. `subject_deletion_audit` — Журнал аудита удалённых дисциплин
| Атрибут | Тип | Ограничения | Описание |
| :--- | :--- | :--- | :--- |
| `audit_id` | `INT` | `PK`, `IDENTITY` | Идентификатор записи аудита |
| `subject_code` | `VARCHAR(20)` | `NOT NULL` | Код удалённого предмета |
| `subject_name` | `VARCHAR(150)` | `NOT NULL` | Название удалённого предмета |
| `affected_grades_count` | `INT` | `NOT NULL` | Количество каскадно удалённых оценок |
| `deleted_at` | `TIMESTAMP` | `NOT NULL`, `DEFAULT CURRENT_TIMESTAMP` | Дата и время удаления |

---

## 4. Отношения между таблицами и целостность данных

| Связь | Тип | Политика удаления | Бизнес-смысл |
| :--- | :--- | :--- | :--- |
| `study_groups` → `students` | `1 : N` | `RESTRICT` | Нельзя удалить группу, пока в ней числятся студенты |
| `departments` → `teachers` | `1 : N` | `RESTRICT` | Нельзя удалить кафедру с действующими преподавателями |
| `subject_categories` → `subjects` | `1 : N` | `RESTRICT` | Каждая дисциплина относится к определённому профилю |
| `subjects` → `course_offerings` | `1 : N` | `CASCADE` | При снятии дисциплины каскадно очищаются её запуски и связанные записи с предварительным аудитом |
| `teachers` → `course_offerings` | `1 : N` | `RESTRICT` | Сохраняется история преподавания курсов |
| `semesters` → `course_offerings` | `1 : N` | `RESTRICT` | Нельзя удалить семестр, в котором проводились занятия |
| `students` ↔ `course_offerings` | `M : N` | `CASCADE` | Реализовано через таблицу `enrollments` |
| `students`, `course_offerings` → `grades` | `1 : N` | `CASCADE` | Оценка всегда привязана к студенту и конкретному запуску курса |

### Дополнительные механизмы целостности и расширения
1. **Частичный уникальный индекс `uq_semesters_single_current`** — гарантирует, что в системе в любой момент времени ровно один семестр может иметь флаг `is_current = TRUE`.
2. **Триггер `trg_check_grade_integrity`** — запрещает выставлять оценку студенту, если он не записан на соответствующий курс в `enrollments`, а также проверяет, что дата оценки не раньше начала семестра.
3. **Триггер `trg_archive_deleted_subject`** — перед удалением предмета из `subjects` автоматически записывает в `subject_deletion_audit` его код, название и количество зависимых оценок, которые будут затронуты каскадным удалением.
4. **Представление `v_student_transcript`** — готовая сводная ведомость успеваемости для быстрого формирования отчётов.
5. **Индексы по внешним ключам** — ускоряют выполнение аналитических `JOIN` и агрегаций.

---

## 5. SQL-запросы к базе данных

### 5.1. Список студентов по определённому предмету
```sql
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
```

### 5.2. Список предметов, которые преподаёт конкретный преподаватель
```sql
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
```

### 5.3. Средний балл студента по всем предметам
```sql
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
```

### 5.4. Рейтинг преподавателей по средней оценке студентов
```sql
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
```

### 5.5. Преподаватели, которые преподавали более 3 предметов за последний год
```sql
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
```

### 5.6. Студенты со средним баллом выше 4 по математическим предметам и ниже 3 по гуманитарным
```sql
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
```

### 5.7. Предметы с наибольшим количеством двоек в текущем семестре
```sql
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
```

### 5.8. Студенты, получившие высший балл (5) по всем своим экзаменам, и их преподаватели
```sql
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
```

### 5.9. Изменение среднего балла студента по годам обучения
```sql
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
```

### 5.10. Группы со средним баллом выше, чем у других групп по аналогичным предметам
```sql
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
```

### 5.11. Вставка записи о новом студенте
```sql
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
```

### 5.12. Обновление контактной информации преподавателя (по ID или по ФИО)
```sql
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
```

### 5.13. Удаление предмета с учётом зависимостей и аудитом
```sql
-- Зависимые записи в course_offerings, enrollments и grades удаляются каскадно,
-- а триггер trg_archive_deleted_subject предварительно фиксирует удаление в subject_deletion_audit.
BEGIN;
    DELETE FROM subjects
    WHERE code = 'OLD-001'
    RETURNING subject_id, code, name;
COMMIT;

SELECT * FROM subject_deletion_audit;
```

### 5.14. Вставка новой оценки студенту
```sql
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
```

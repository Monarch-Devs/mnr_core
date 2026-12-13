-- FRAMEWORK GROUPS

CREATE TABLE IF NOT EXISTS `groups` (
    `name` VARCHAR(64) NOT NULL,
    `label` VARCHAR(64) NOT NULL,
    `kind` ENUM('civ', 'gov', 'ems', 'ilg') NOT NULL,
    PRIMARY KEY (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `group_grades` (
    `group_name` VARCHAR(64)  NOT NULL,
    `grade` TINYINT UNSIGNED NOT NULL,
    `label` VARCHAR(64)  NOT NULL,
    PRIMARY KEY (`group_name`, `grade`),
    FOREIGN KEY (`group_name`) REFERENCES `groups` (`name`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `group_funds` (
    `name` VARCHAR(64) NOT NULL,
    `money` INT UNSIGNED NOT NULL DEFAULT 0,
    `bank` INT UNSIGNED NOT NULL DEFAULT 0,
    `black_money` INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`name`),
    FOREIGN KEY (`name`) REFERENCES `groups` (`name`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- FRAMEWORK SYSTEM

CREATE TABLE IF NOT EXISTS `users` (
    `user_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `last_login` DATETIME DEFAULT NULL,
    PRIMARY KEY (`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `users_identifiers` (
    `user_id` INT UNSIGNED NOT NULL,
    `kind` ENUM('license', 'license2', 'fivem', 'steam', 'discord', 'hwid') NOT NULL,
    `value` VARCHAR(128) NOT NULL,
    PRIMARY KEY (`kind`, `value`),
    INDEX `idx_user_id` (`user_id`),
    CONSTRAINT `fk_user_identifiers` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `admins_groups` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `name` VARCHAR(64) NOT NULL UNIQUE,
    `order` SMALLINT UNSIGNED NOT NULL UNIQUE,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `admins` (
    `admin_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `user_id` INT UNSIGNED NOT NULL UNIQUE,
    `name` VARCHAR(128) DEFAULT NULL,
    `group` VARCHAR(64) DEFAULT NULL,
    `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `last_login` DATETIME DEFAULT NULL,
    PRIMARY KEY (`admin_id`),
    INDEX `idx_admin_group` (`group`),
    CONSTRAINT `fk_admin_users` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE CASCADE,
    CONSTRAINT `fk_admin_group` FOREIGN KEY (`group`) REFERENCES `admins_groups` (`name`) ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `users_mod_actions` (
    `action_id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `user_id` INT UNSIGNED NOT NULL,
    `kind` ENUM('ban', 'warn', 'kick', 'note') NOT NULL,
    `author_id` INT UNSIGNED DEFAULT NULL,
    `reason` TEXT NOT NULL,
    `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `expiration` DATETIME DEFAULT NULL,
    `revoked_by` INT UNSIGNED DEFAULT NULL,
    `revoked_at` DATETIME DEFAULT NULL,
    `revoke_reason` TEXT DEFAULT NULL,
    PRIMARY KEY (`action_id`),
    INDEX `idx_user_actions` (`user_id`, `created_at`),
    INDEX `idx_action_status` (`user_id`, `revoked_at`, `expiration`),
    CONSTRAINT `fk_user_actions_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE CASCADE,
    CONSTRAINT `fk_user_actions_author` FOREIGN KEY (`author_id`) REFERENCES `admins` (`admin_id`) ON DELETE SET NULL,
    CONSTRAINT `fk_user_actions_revoker` FOREIGN KEY (`revoked_by`) REFERENCES `admins` (`admin_id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- FRAMEWORK CHARACTERS

CREATE TABLE IF NOT EXISTS `char_slots` (
    `user_id` INT UNSIGNED NOT NULL,
    `slots` TINYINT UNSIGNED NOT NULL DEFAULT 2,
    PRIMARY KEY (`user_id`),
    FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `characters` (
    `char_id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `user_id` INT UNSIGNED NOT NULL,
    `slot` TINYINT UNSIGNED NOT NULL,
    `firstname` VARCHAR(50) NOT NULL,
    `lastname` VARCHAR(50) NOT NULL,
    `gender` ENUM('M', 'F', 'X') NOT NULL,
    `origin` VARCHAR(50) NOT NULL,
    `birthdate` DATE NOT NULL,
    PRIMARY KEY (`char_id`),
    FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE CASCADE,
    UNIQUE KEY `unique_user_slot` (`user_id`, `slot`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `char_docs` (
    `char_id` INT UNSIGNED NOT NULL,
    `type` VARCHAR(64) NOT NULL,
    `issued` DATE NOT NULL,
    `expiry` DATE NULL DEFAULT NULL,
    PRIMARY KEY (`char_id`, `type`),
    FOREIGN KEY (`char_id`) REFERENCES `characters` (`char_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `char_money` (
    `char_id` INT UNSIGNED NOT NULL,
    `money` INT UNSIGNED NOT NULL DEFAULT 0,
    `bank` INT UNSIGNED NOT NULL DEFAULT 0,
    `black_money` INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`char_id`),
    FOREIGN KEY (`char_id`) REFERENCES `characters` (`char_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `char_groups` (
    `char_id` INT UNSIGNED NOT NULL,
    `slot` TINYINT UNSIGNED NOT NULL,
    `kind` ENUM('civ', 'gov', 'ems', 'ilg') NOT NULL,
    `name` VARCHAR(64) NOT NULL,
    `grade` TINYINT UNSIGNED NOT NULL DEFAULT 1,
    `duty` TINYINT(1) NOT NULL DEFAULT 0,
    PRIMARY KEY (`char_id`, `slot`),
    UNIQUE KEY `unique_group_name` (`char_id`, `name`),
    FOREIGN KEY (`char_id`) REFERENCES `characters` (`char_id`) ON DELETE CASCADE,
    FOREIGN KEY (`name`) REFERENCES `groups` (`name`) ON DELETE CASCADE,
    CONSTRAINT `fk_char_groups_grade` FOREIGN KEY (`name`, `grade`) REFERENCES `group_grades` (`group_name`, `grade`) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `char_flags` (
    `char_id` INT UNSIGNED NOT NULL,
    `dead` TINYINT(1) NOT NULL DEFAULT 0,
    `jail` TINYINT(1) NOT NULL DEFAULT 0,
    `cuff` TINYINT(1) NOT NULL DEFAULT 0,
    `anim` TINYINT(1) NOT NULL DEFAULT 0,
    PRIMARY KEY (`char_id`),
    FOREIGN KEY (`char_id`) REFERENCES `characters` (`char_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `char_status` (
    `char_id` INT UNSIGNED NOT NULL,
    `health` TINYINT UNSIGNED NOT NULL DEFAULT 200,
    `armour` TINYINT UNSIGNED NOT NULL DEFAULT 0,
    `hunger` TINYINT UNSIGNED NOT NULL DEFAULT 100,
    `thirst` TINYINT UNSIGNED NOT NULL DEFAULT 100,
    `stress` TINYINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`char_id`),
    FOREIGN KEY (`char_id`) REFERENCES `characters` (`char_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `char_position` (
    `char_id` INT UNSIGNED NOT NULL,
    `x` FLOAT NOT NULL,
    `y` FLOAT NOT NULL,
    `z` FLOAT NOT NULL,
    `w` FLOAT NOT NULL,
    PRIMARY KEY (`char_id`),
    FOREIGN KEY (`char_id`) REFERENCES `characters` (`char_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
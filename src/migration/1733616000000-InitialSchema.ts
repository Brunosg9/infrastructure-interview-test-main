import type { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Initial schema, equivalent to what `synchronize: true` used to create.
 * Schema changes are versioned as migrations and applied by a dedicated
 * job before a new release starts serving traffic.
 */
export class InitialSchema1733616000000 implements MigrationInterface {
  name = 'InitialSchema1733616000000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(
      'CREATE TABLE `category` (' +
        '`id` int NOT NULL AUTO_INCREMENT, ' +
        '`name` varchar(255) NOT NULL, ' +
        'PRIMARY KEY (`id`)' +
        ') ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',
    );
    await queryRunner.query(
      'CREATE TABLE `post` (' +
        '`id` int NOT NULL AUTO_INCREMENT, ' +
        '`title` varchar(255) NOT NULL, ' +
        '`text` text NOT NULL, ' +
        'PRIMARY KEY (`id`)' +
        ') ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',
    );
    await queryRunner.query(
      'CREATE TABLE `post_categories_category` (' +
        '`postId` int NOT NULL, ' +
        '`categoryId` int NOT NULL, ' +
        'INDEX `IDX_93b566d522b73cb8bc46f7405b` (`postId`), ' +
        'INDEX `IDX_a5e63f80ca58e7296d5864bd2d` (`categoryId`), ' +
        'PRIMARY KEY (`postId`, `categoryId`)' +
        ') ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',
    );
    await queryRunner.query(
      'ALTER TABLE `post_categories_category` ' +
        'ADD CONSTRAINT `FK_93b566d522b73cb8bc46f7405bd` FOREIGN KEY (`postId`) ' +
        'REFERENCES `post`(`id`) ON DELETE CASCADE ON UPDATE CASCADE',
    );
    await queryRunner.query(
      'ALTER TABLE `post_categories_category` ' +
        'ADD CONSTRAINT `FK_a5e63f80ca58e7296d5864bd2d3` FOREIGN KEY (`categoryId`) ' +
        'REFERENCES `category`(`id`) ON DELETE CASCADE ON UPDATE CASCADE',
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(
      'ALTER TABLE `post_categories_category` DROP FOREIGN KEY `FK_a5e63f80ca58e7296d5864bd2d3`',
    );
    await queryRunner.query(
      'ALTER TABLE `post_categories_category` DROP FOREIGN KEY `FK_93b566d522b73cb8bc46f7405bd`',
    );
    await queryRunner.query('DROP TABLE `post_categories_category`');
    await queryRunner.query('DROP TABLE `post`');
    await queryRunner.query('DROP TABLE `category`');
  }
}

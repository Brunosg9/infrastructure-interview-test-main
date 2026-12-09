import { z } from 'zod';

const MYSQL_INT_MAX = 2_147_483_647;

export const postIdParamsSchema = z.object({
  id: z.coerce.number().int().min(1).max(MYSQL_INT_MAX),
});

/** Bounded pagination: listing endpoints never return an unbounded result set. */
export const listPostsQuerySchema = z.object({
  limit: z.coerce.number().int().min(1).max(100).default(20),
  offset: z.coerce.number().int().min(0).default(0),
});

export const createPostSchema = z
  .object({
    title: z.string().trim().min(1).max(255),
    text: z.string().min(1).max(65_535),
    categories: z
      .array(z.object({ name: z.string().trim().min(1).max(255) }).strict())
      .max(20)
      .default([]),
  })
  .strict();

export type CreatePostInput = z.infer<typeof createPostSchema>;

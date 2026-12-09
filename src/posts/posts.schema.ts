import { z } from 'zod';

const INT_MAX = 2_147_483_647;

export const idSchema = z.object({
  id: z.coerce.number().int().min(1).max(INT_MAX),
});

export const pageSchema = z.object({
  limit: z.coerce.number().int().min(1).max(100).default(20),
  offset: z.coerce.number().int().min(0).default(0),
});

export const postSchema = z
  .object({
    title: z.string().trim().min(1).max(255),
    text: z.string().min(1).max(65_535),
    categories: z
      .array(z.object({ name: z.string().trim().min(1).max(255) }).strict())
      .max(20)
      .default([]),
  })
  .strict();

export type PostInput = z.infer<typeof postSchema>;

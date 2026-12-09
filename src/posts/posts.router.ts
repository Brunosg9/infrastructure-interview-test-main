import { Router } from 'express';
import type { DataSource } from 'typeorm';
import { Post } from '../entity/Post';
import { HttpError } from '../errors';
import { createPostSchema, listPostsQuerySchema, postIdParamsSchema } from './posts.schema';

export function postsRouter(dataSource: DataSource): Router {
  const router = Router();
  const posts = dataSource.getRepository(Post);

  router.get('/', async (req, res) => {
    const { limit, offset } = listPostsQuerySchema.parse(req.query);
    const items = await posts.find({
      relations: { categories: true },
      order: { id: 'ASC' },
      take: limit,
      skip: offset,
    });
    res.json(items);
  });

  router.get('/:id', async (req, res) => {
    const { id } = postIdParamsSchema.parse(req.params);
    const post = await posts.findOne({ where: { id }, relations: { categories: true } });
    if (!post) {
      throw new HttpError(404, 'Post not found');
    }
    res.json(post);
  });

  router.post('/', async (req, res) => {
    const input = createPostSchema.parse(req.body);
    const saved = await posts.save(posts.create(input));
    res.status(201).location(`${req.baseUrl}/${saved.id}`).json(saved);
  });

  return router;
}

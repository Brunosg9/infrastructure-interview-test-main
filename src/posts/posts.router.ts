import { Router } from 'express';
import type { DataSource } from 'typeorm';
import { Post } from '../entity/Post';
import { HttpError } from '../errors';
import { idSchema, pageSchema, postSchema } from './posts.schema';

export function postsRouter(db: DataSource): Router {
  const router = Router();
  const posts = db.getRepository(Post);

  router.get('/', async (req, res) => {
    const { limit, offset } = pageSchema.parse(req.query);
    const items = await posts.find({
      relations: { categories: true },
      order: { id: 'ASC' },
      take: limit,
      skip: offset,
    });
    res.json(items);
  });

  router.get('/:id', async (req, res) => {
    const { id } = idSchema.parse(req.params);
    const post = await posts.findOne({ where: { id }, relations: { categories: true } });
    if (!post) {
      throw new HttpError(404, 'Post not found');
    }
    res.json(post);
  });

  router.post('/', async (req, res) => {
    const input = postSchema.parse(req.body);
    const saved = await posts.save(posts.create(input));
    res.status(201).location(`${req.baseUrl}/${saved.id}`).json(saved);
  });

  return router;
}

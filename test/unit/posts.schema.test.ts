import { createPostSchema, listPostsQuerySchema, postIdParamsSchema } from '../../src/posts/posts.schema';

describe('createPostSchema', () => {
  it('accepts a valid post and defaults categories', () => {
    expect(createPostSchema.parse({ title: ' Hello ', text: 'World' })).toEqual({
      title: 'Hello',
      text: 'World',
      categories: [],
    });
  });

  it.each([
    ['missing title', { text: 'x' }],
    ['empty title', { title: '  ', text: 'x' }],
    ['title too long', { title: 'a'.repeat(256), text: 'x' }],
    ['unknown field (mass assignment)', { title: 't', text: 'x', id: 42 }],
    ['category with id (mass assignment)', { title: 't', text: 'x', categories: [{ id: 1, name: 'n' }] }],
    ['too many categories', { title: 't', text: 'x', categories: Array(21).fill({ name: 'n' }) }],
  ])('rejects %s', (_name, input) => {
    expect(createPostSchema.safeParse(input).success).toBe(false);
  });
});

describe('listPostsQuerySchema', () => {
  it('defaults to a bounded page', () => {
    expect(listPostsQuerySchema.parse({})).toEqual({ limit: 20, offset: 0 });
  });

  it.each([{ limit: '0' }, { limit: '101' }, { offset: '-1' }, { limit: 'abc' }])('rejects %o', (query) => {
    expect(listPostsQuerySchema.safeParse(query).success).toBe(false);
  });
});

describe('postIdParamsSchema', () => {
  it.each(['0', '-1', '1.5', 'abc', '2147483648'])('rejects id %s', (id) => {
    expect(postIdParamsSchema.safeParse({ id }).success).toBe(false);
  });

  it('coerces a numeric id', () => {
    expect(postIdParamsSchema.parse({ id: '7' })).toEqual({ id: 7 });
  });
});

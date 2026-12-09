// Used by the TypeORM CLI: npm run typeorm -- migration:generate src/migration/<Name>
import { loadConfig } from './config';
import { createDataSource } from './data-source';

export default createDataSource(loadConfig());

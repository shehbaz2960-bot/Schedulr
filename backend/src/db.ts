import 'dotenv/config';
import mysql, {PoolConnection, RowDataPacket, ResultSetHeader} from 'mysql2/promise';
const required = (name: string): string => {
  const value = process.env[name];
  if (!value) throw new Error(`Set ${name} in backend/.env`);
  return value;
};
const host = process.env.DB_HOST || '127.0.0.1';
if (!['127.0.0.1','localhost'].includes(host)) throw new Error('Phase 7 only supports local MySQL. Cloud TLS is a later phase.');
export const pool = mysql.createPool({host, port:Number(process.env.DB_PORT || 3306), user:required('DB_USER'), password:required('DB_PASSWORD'), database:process.env.DB_NAME || 'schedulr', connectionLimit:5, supportBigNumbers:true, bigNumberStrings:true, charset:'utf8mb4', timezone:'Z'});
export type Conn = typeof pool | PoolConnection;
export async function rows(db: Conn, sql: string, values: (string|number|null|Buffer)[] = []) {
  const [result] = await db.execute<RowDataPacket[]>(sql, values);
  return result;
}
export async function change(db: Conn, sql: string, values: (string|number|null|Buffer)[] = []) {
  const [result] = await db.execute<ResultSetHeader>(sql, values);
  return result;
}
export async function transaction<T>(fn:(db:PoolConnection)=>Promise<T>):Promise<T> {
  const db = await pool.getConnection();
  try { await db.beginTransaction(); const value = await fn(db); await db.commit(); return value; }
  catch (err) { await db.rollback(); throw err; }
  finally { db.release(); }
}
export async function lastId(db:Conn):Promise<string> {
  const result = await rows(db,'SELECT CAST(LAST_INSERT_ID() AS CHAR) AS id');
  return String(result[0].id);
}

import {createHash,randomBytes,randomUUID} from 'node:crypto';
import {pool,transaction,change,lastId} from './db';
// Local development only. No actual login/password is enabled for fixture accounts.
async function main() {
  const args=process.argv.slice(2);
  if(args[0]==='--cleanup') {
    const email=args[1] || '';
    if(!/^phase7-[0-9a-f-]{36}@example\.invalid$/.test(email)) throw new Error('Supply the exact generated fixture email');
    const result=await change(pool,'DELETE FROM users WHERE email=?',[email]);
    console.log(`Fixture accounts deleted: ${result.affectedRows}`);return;
  }
  if(args.length) throw new Error('Use npm run fixture or npm run fixture -- --cleanup <email>');
  const email=`phase7-${randomUUID()}@example.invalid`;
  const token=randomBytes(32).toString('hex');
  const digest=createHash('sha256').update(token).digest();
  await transaction(async db=>{
    await change(db,"INSERT INTO users(display_name,email,password_hash,email_verified_at) VALUES ('Local API tester',?,'!fixture-no-password-login',CURRENT_TIMESTAMP(6))",[email]);
    const uid=await lastId(db);
    await change(db,'INSERT INTO user_preferences(user_id) VALUES (?)',[uid]);
    await change(db,"INSERT INTO scenarios(user_id,name,kind) VALUES (?,'Current workspace','workspace')",[uid]);
    await change(db,'INSERT INTO user_sessions(user_id,refresh_token_digest,expires_at) VALUES (?,?,CURRENT_TIMESTAMP(6)+INTERVAL 1 DAY)',[uid,digest]);
  });
  console.log(`Local fixture email: ${email}\nPostman bearer token (expires in 24 hours):\n${token}\nKeep this token private. It is NOT a production login.`);
}
main().catch(e=>{console.error(e.code || e.message);process.exitCode=1;}).finally(()=>pool.end());

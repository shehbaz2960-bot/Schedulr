import express, {Request, Response, NextFunction} from 'express';
import {createHash} from 'node:crypto';
import {pool, rows, change, transaction, lastId, Conn} from './db';
import {ApiError, id, scenarioName, processInput, workloadLimit, preferencesInput} from './validation';
const app = express();
app.disable('x-powered-by');
app.use(express.json({limit:'64kb'}));
const route = (fn:(req:Request,res:Response)=>Promise<unknown>) => (req:Request,res:Response,next:NextFunction) => { void fn(req,res).catch(next); };
const user = (res:Response):string => String(res.locals.userId);
const scenario = async (db:Conn, uid:string, sid:string, lock=false) => {
  const result = await rows(db,`SELECT id, name, kind, created_at AS createdAt, updated_at AS updatedAt FROM scenarios WHERE id=? AND user_id=?${lock?' FOR UPDATE':''}`, [sid,uid]);
  if (!result.length) throw new ApiError(404,'Scenario not found');
  return result[0];
};
const processRows = async (db:Conn, sid:string) => {
  const result = await rows(db,'SELECT id, name, arrival_time AS arrivalTime, burst_time AS burstTime, priority FROM processes WHERE scenario_id=? ORDER BY sort_order',[sid]);
  return result.map((p,i)=>({...p, id:String(p.id), processId:`P${i+1}`}));
};
const processRecord = async (db:Conn,sid:string,pid:string) => {
  const result = await processRows(db,sid);
  const match = result.find(p=>p.id===pid);
  if (!match) throw new ApiError(404,'Process not found');
  return match;
};
app.get('/api/health', route(async(_req,res)=>{res.json({status:'ok',service:'schedulr-api',phase:7});}));
app.get('/api/health/db', route(async(_req,res)=>{
  const [r] = await rows(pool,`SELECT COUNT(*) AS count FROM information_schema.tables WHERE table_schema=DATABASE() AND table_name IN ('users','auth_challenges','user_sessions','user_preferences','scenarios','processes','simulation_batches','simulation_inputs','simulation_runs','simulation_metrics','gantt_segments')`);
  const count = Number(r.count);
  res.status(count===11?200:503).json({status:count===11?'ok':'schema_incomplete',tables:count});
}));
// Local Postman sessions only: tokens are issued by the fixture CLI, not an HTTP bypass.
app.use('/api', (req:Request,res:Response,next:NextFunction)=>{
  void (async()=>{
    const match = /^Bearer ([0-9a-f]{64})$/i.exec(req.get('authorization') || '');
    if (!match) throw new ApiError(401,'A valid bearer session is required');
    const digest = createHash('sha256').update(match[1]).digest();
    const result = await rows(pool,`SELECT s.user_id FROM user_sessions s JOIN users u ON u.id=s.user_id WHERE s.refresh_token_digest=? AND s.revoked_at IS NULL AND s.expires_at>CURRENT_TIMESTAMP(6) AND u.email_verified_at IS NOT NULL`,[digest]);
    if (!result.length) throw new ApiError(401,'Invalid or expired session');
    res.locals.userId=String(result[0].user_id); next();
  })().catch(next);
});
app.get('/api/me', route(async(_req,res)=>{
  const [r] = await rows(pool,'SELECT id, display_name AS displayName, email, email_verified_at AS emailVerifiedAt FROM users WHERE id=?',[user(res)]);
  if (!r) throw new ApiError(404,'Account not found');
  res.json(r);
}));
app.get('/api/scenarios', route(async(_req,res)=>{
  res.json(await rows(pool,'SELECT id, name, kind, created_at AS createdAt, updated_at AS updatedAt FROM scenarios WHERE user_id=? ORDER BY kind, id',[user(res)]));
}));
app.post('/api/scenarios', route(async(req,res)=>{
  const name = scenarioName(req.body);
  const result=await transaction(async db=>{
    await change(db,"INSERT INTO scenarios(user_id,name,kind) VALUES (?,?,'saved')",[user(res),name]);
    return scenario(db,user(res),await lastId(db));
  }); res.status(201).json(result);
}));
app.get('/api/scenarios/:sid', route(async(req,res)=>{
  const sid=id(req.params.sid); const uid=user(res);
  res.json(await transaction(async db=>({...await scenario(db,uid,sid,true),processes:await processRows(db,sid)})));
}));
app.put('/api/scenarios/:sid', route(async(req,res)=>{
  const sid=id(req.params.sid), name=scenarioName(req.body), uid=user(res);
  res.json(await transaction(async db=>{
    const current=await scenario(db,uid,sid,true);
    if(current.kind==='workspace') throw new ApiError(400,'Workspace cannot be renamed');
    await change(db,'UPDATE scenarios SET name=? WHERE id=?',[name,sid]);
    return scenario(db,uid,sid);
  }));
}));
app.delete('/api/scenarios/:sid', route(async(req,res)=>{
  const sid=id(req.params.sid),uid=user(res);
  await transaction(async db=>{
    const current=await scenario(db,uid,sid,true);
    if(current.kind==='workspace') throw new ApiError(400,'Workspace cannot be deleted');
    await change(db,'DELETE FROM scenarios WHERE id=?',[sid]);
  }); res.status(204).end();
}));
app.get('/api/scenarios/:sid/processes', route(async(req,res)=>{
  const sid=id(req.params.sid),uid=user(res);
  res.json(await transaction(async db=>{await scenario(db,uid,sid,true);return processRows(db,sid);}));
}));
app.post('/api/scenarios/:sid/processes', route(async(req,res)=>{
  const sid=id(req.params.sid),uid=user(res),p=processInput(req.body);
  const result=await transaction(async db=>{
    await scenario(db,uid,sid,true);
    const [r]=await rows(db,'SELECT COUNT(*) AS n, COALESCE(SUM(burst_time),0) AS total, COALESCE(MAX(sort_order),0) AS maxOrder FROM processes WHERE scenario_id=?',[sid]);
    workloadLimit(Number(r.n)+1,Number(r.total)+p.burstTime);
    await change(db,'INSERT INTO processes(scenario_id,sort_order,name,arrival_time,burst_time,priority) VALUES (?,?,?,?,?,?)',[sid,Number(r.maxOrder)+1,p.name,p.arrivalTime,p.burstTime,p.priority]);
    return processRecord(db,sid,await lastId(db));
  });res.status(201).json(result);
}));
app.put('/api/scenarios/:sid/processes/:pid', route(async(req,res)=>{
  const sid=id(req.params.sid),pid=id(req.params.pid),uid=user(res),p=processInput(req.body);
  res.json(await transaction(async db=>{
    await scenario(db,uid,sid,true);await processRecord(db,sid,pid);
    const [r]=await rows(db,'SELECT COUNT(*) AS n, COALESCE(SUM(CASE WHEN id<>? THEN burst_time ELSE 0 END),0) AS total FROM processes WHERE scenario_id=?',[pid,sid]);
    workloadLimit(Number(r.n),Number(r.total)+p.burstTime);
    await change(db,'UPDATE processes SET name=?,arrival_time=?,burst_time=?,priority=? WHERE id=? AND scenario_id=?',[p.name,p.arrivalTime,p.burstTime,p.priority,pid,sid]);
    return processRecord(db,sid,pid);
  }));
}));
app.delete('/api/scenarios/:sid/processes/:pid', route(async(req,res)=>{
  const sid=id(req.params.sid),pid=id(req.params.pid),uid=user(res);
  await transaction(async db=>{
    await scenario(db,uid,sid,true);await processRecord(db,sid,pid);
    await change(db,'DELETE FROM processes WHERE id=? AND scenario_id=?',[pid,sid]);
    // Ascending updates avoid unique-key collisions while compacting gaps.
    const remaining=await rows(db,'SELECT id,sort_order FROM processes WHERE scenario_id=? ORDER BY sort_order',[sid]);
    for(const [i,r] of remaining.entries()) if(Number(r.sort_order)!==i+1) await change(db,'UPDATE processes SET sort_order=? WHERE id=?',[i+1,String(r.id)]);
  });res.status(204).end();
}));
app.get('/api/preferences', route(async(_req,res)=>{
  const [r]=await rows(pool,'SELECT theme, playback_speed AS playbackSpeed, timeline_mode AS timelineMode FROM user_preferences WHERE user_id=?',[user(res)]);
  if(!r) throw new ApiError(404,'Preferences not found');
  res.json({...r,playbackSpeed:Number(r.playbackSpeed)});
}));
app.put('/api/preferences', route(async(req,res)=>{
  const p=preferencesInput(req.body);
  await change(pool,`INSERT INTO user_preferences(user_id,theme,playback_speed,timeline_mode) VALUES(?,?,?,?) ON DUPLICATE KEY UPDATE theme=?,playback_speed=?,timeline_mode=?`,[user(res),p.theme,p.playbackSpeed,p.timelineMode,p.theme,p.playbackSpeed,p.timelineMode]);res.json(p);
}));
app.use((_req,res)=>{res.status(404).json({error:'Endpoint not found'});});
app.use((err:unknown,_req:Request,res:Response,_next:NextFunction)=>{
  if(err instanceof ApiError){res.status(err.status).json({error:err.message});return;}
  const e=err as {code?:string,status?:number};
  if(e.status===400 || e.status===413){res.status(e.status).json({error:e.status===400?'Invalid JSON':'Request too large'});return;}
  if(e.code==='ER_DUP_ENTRY'){res.status(409).json({error:'Record already exists'});return;}
  console.error('Request failed:',e.code || 'internal error');res.status(500).json({error:'Internal server error; check the local server console'});
});
const port=Number(process.env.PORT || 3000);
const server=app.listen(port,'127.0.0.1',()=>console.log(`Schedulr API: http://127.0.0.1:${port}/api/health`));
for(const signal of ['SIGINT','SIGTERM'] as const) process.on(signal,()=>{server.close(()=>{void pool.end().finally(()=>process.exit(0));});});

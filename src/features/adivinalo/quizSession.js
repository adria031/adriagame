// Quiz RPCs return raw values, unlike the envelope used by roomRpc.
export async function quizRpc(client, operation, parameters) {
  const {data,error} = await client.rpc(operation,parameters).abortSignal(AbortSignal.timeout(10000));
  if(error) throw new Error(error.message || 'QUIZ_RPC_FAILED');
  return data;
}
export const startQuiz = (client,roomId) => quizRpc(client,'quiz_start',{p_room_id:roomId});
export const tickQuiz = (client,matchId) => quizRpc(client,'quiz_tick',{p_match_id:matchId});
export const readQuiz = (client,roomId) => quizRpc(client,'quiz_state',{p_room_id:roomId});
export const submitQuiz = (client,matchId,position,response) => quizRpc(client,'quiz_submit_answer',{p_match_id:matchId,p_position:position,p_response:response});
export function quizRemaining(view,now=performance.now()) {
  if(!view?.deadline) return null;
  return Math.max(0,Date.parse(view.deadline)-Date.parse(view.server_now)-Math.max(0,now-view.clockAnchor));
}

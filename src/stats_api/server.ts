// M8 : une petite API qui TOURNE EN CONTINU dans un conteneur Fargate.
// Différence avec une Lambda : pas de handler appelé à chaque requête, un serveur HTTP qui écoute un port.
import { createServer } from "node:http";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, ScanCommand } from "@aws-sdk/lib-dynamodb";

const TABLE_NAME = process.env.TABLE_NAME; // ① le même nom de variable que pour la Lambda process_activity
const PORT = Number(process.env.PORT ?? 8080);

const db = DynamoDBDocumentClient.from(new DynamoDBClient({}));

// Les lignes écrites par la Step Function du M3 ont un id de la forme « stats#<semaine>#<sport> ».
async function readStats() {
  const out = await db.send(new ScanCommand({
    TableName: TABLE_NAME,
    FilterExpression: "begins_with(id, :prefix)",
    ExpressionAttributeValues: { ":prefix": "stats#" }, // ② le début de l'id des lignes de stats
  }));
  return (out.Items ?? []).map((item) => {
    const [, week, sport] = String(item.id).split("#");
    return { week, sport, count: item.count };
  });
}

const server = createServer(async (req, res) => {
  // ③ la route que l'ALB appelle toutes les 30 s pour savoir si la tâche est en vie
  if (req.url === "/health") {
    res.writeHead(200, { "content-type": "text/plain" }).end("ok");
    return;
  }
  if (req.url === "/stats") {
    try {
      const stats = await readStats();
      res.writeHead(200, { "content-type": "application/json" }).end(JSON.stringify(stats));
    } catch (err) {
      console.log(JSON.stringify({ level: "error", msg: "scan failed", error: String(err) }));
      res.writeHead(500).end();
    }
    return;
  }
  res.writeHead(404).end();
});

server.listen(PORT, () => console.log(JSON.stringify({ msg: "listening", port: PORT })));

// ④ Avant d'arrêter une tâche, ECS envoie un signal, puis attend 30 s : on ferme proprement.
process.on("SIGTERM", () => server.close(() => process.exit(0)));

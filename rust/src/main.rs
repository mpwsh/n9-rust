use bytes::Bytes;
use chrono::Utc;
use mini_redis::clients::Client;
use std::error::Error;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::{UnixListener, UnixStream};
use tokio::sync::{Mutex, RwLock, broadcast};

const SOCKET_PATH: &str = "/tmp/mq-monitor.sock";
const DEFAULT_SERVER: &str = "127.0.0.1:6379";

#[derive(Clone)]
struct AppState {
    server_addr: Arc<RwLock<String>>,
    client: Arc<RwLock<Option<Client>>>,
}

impl AppState {
    async fn new() -> Self {
        AppState {
            server_addr: Arc::new(RwLock::new(DEFAULT_SERVER.to_string())),
            client: Arc::new(RwLock::new(None)),
        }
    }

    async fn connect(&self) -> Result<(), Box<dyn Error + Send + Sync>> {
        let addr = self.server_addr.read().await.clone();
        let client = Client::connect(&addr).await?;
        *self.client.write().await = Some(client);
        Ok(())
    }

    async fn ensure_connected(&self) -> Result<(), Box<dyn Error + Send + Sync>> {
        if self.client.read().await.is_none() {
            self.connect().await?;
        }
        Ok(())
    }
}

#[derive(Debug, Clone)]
enum Command {
    SetServer {
        address: String,
    },
    Subscribe {
        channel: String,
    },
    Get {
        key: String,
    },
    Set {
        key: String,
        value: String,
        expires_ms: Option<u64>,
    },
    Publish {
        channel: String,
        message: String,
    },
}

impl Command {
    fn parse(input: &str) -> Result<Self, String> {
        let trimmed = input.trim();

        if let Some(addr) = trimmed.strip_prefix("SET_SERVER:") {
            return Ok(Command::SetServer {
                address: addr.trim().to_string(),
            });
        }

        if let Some(channel) = trimmed.strip_prefix("SUBSCRIBE:") {
            return Ok(Command::Subscribe {
                channel: channel.trim().to_string(),
            });
        }

        if let Some(key) = trimmed.strip_prefix("GET:") {
            return Ok(Command::Get {
                key: key.trim().to_string(),
            });
        }

        if let Some(data) = trimmed.strip_prefix("SET:") {
            let parts: Vec<&str> = data.split(',').collect();
            if parts.is_empty() {
                return Err("Invalid SET format".to_string());
            }

            let kv_parts: Vec<&str> = parts[0].split('=').collect();
            if kv_parts.len() != 2 {
                return Err("Invalid SET format: use key=value".to_string());
            }

            let key = kv_parts[0].trim().to_string();
            let value = kv_parts[1].trim().to_string();

            let expires_ms = if parts.len() > 1 {
                let expire_parts: Vec<&str> = parts[1].split('=').collect();
                if expire_parts.len() == 2 && expire_parts[0].trim() == "expires" {
                    expire_parts[1].trim().parse::<u64>().ok()
                } else {
                    None
                }
            } else {
                None
            };

            return Ok(Command::Set {
                key,
                value,
                expires_ms,
            });
        }

        if let Some(data) = trimmed.strip_prefix("PUBLISH:") {
            let parts: Vec<&str> = data.splitn(2, '=').collect();
            if parts.len() != 2 {
                return Err("Invalid PUBLISH format: use channel=message".to_string());
            }

            return Ok(Command::Publish {
                channel: parts[0].trim().to_string(),
                message: parts[1].trim().to_string(),
            });
        }

        Err(format!("Unknown command: {}", trimmed))
    }
}

#[derive(Debug, Clone)]
enum MessageType {
    Info,
    Error,
    GetResult,
    SetResult,
    PublishResult,
    SubscriptionMessage,
}

impl MessageType {
    fn as_str(&self) -> &str {
        match self {
            MessageType::Info => "INFO",
            MessageType::Error => "ERROR",
            MessageType::GetResult => "GET_RESULT",
            MessageType::SetResult => "SET_RESULT",
            MessageType::PublishResult => "PUBLISH_RESULT",
            MessageType::SubscriptionMessage => "MSG",
        }
    }
}

#[derive(Clone, Debug)]
struct Message {
    msg_type: MessageType,
    timestamp: i64,
    content: String,
}

impl Message {
    fn new(msg_type: MessageType, content: String) -> Self {
        Message {
            msg_type,
            timestamp: Utc::now().timestamp_millis(),
            content,
        }
    }

    fn info(content: String) -> Self {
        Self::new(MessageType::Info, content)
    }

    fn error(content: String) -> Self {
        Self::new(MessageType::Error, content)
    }

    fn get_result(key: &str, value: Option<String>) -> Self {
        let content = match value {
            Some(v) => format!("{}={}", key, v),
            None => format!("{}=(nil)", key),
        };
        Self::new(MessageType::GetResult, content)
    }

    fn set_result(success: bool) -> Self {
        Self::new(
            MessageType::SetResult,
            if success { "OK" } else { "FAILED" }.to_string(),
        )
    }

    fn publish_result(channel: &str) -> Self {
        Self::new(
            MessageType::PublishResult,
            format!("Published to {}", channel),
        )
    }

    fn subscription(channel: &str, content: &str) -> Self {
        Self::new(
            MessageType::SubscriptionMessage,
            format!("{}:{}", channel, content),
        )
    }

    fn to_string(&self) -> String {
        format!(
            "{}|{}|{}\n",
            self.msg_type.as_str(),
            self.timestamp,
            self.content
        )
    }
}

async fn handle_client(
    stream: UnixStream,
    tx: broadcast::Sender<Message>,
    state: Arc<AppState>,
) -> Result<(), Box<dyn Error + Send + Sync>> {
    println!("Client connected");

    let (reader, writer) = stream.into_split();
    let writer = Arc::new(Mutex::new(writer));
    let mut reader = BufReader::new(reader);
    let mut rx = tx.subscribe();

    // Handle incoming commands from Qt app
    let tx_clone = tx.clone();
    let state_clone = state.clone();
    let writer_clone = writer.clone();

    let read_handle = tokio::spawn(async move {
        let mut line = String::new();
        loop {
            line.clear();
            match reader.read_line(&mut line).await {
                Ok(0) => break, // Connection closed
                Ok(_) => {
                    let response = match Command::parse(&line) {
                        Ok(cmd) => execute_command(cmd, &state_clone, tx_clone.clone()).await,
                        Err(e) => Message::error(e),
                    };

                    // Send response back to client
                    let mut w = writer_clone.lock().await;
                    if let Err(e) = w.write_all(response.to_string().as_bytes()).await {
                        eprintln!("Failed to write response: {}", e);
                        break;
                    }
                }
                Err(e) => {
                    eprintln!("Read error: {}", e);
                    break;
                }
            }
        }
    });

    // Send broadcast messages to Qt app
    let writer_clone = writer.clone();
    let write_handle = tokio::spawn(async move {
        loop {
            match rx.recv().await {
                Ok(msg) => {
                    let data = msg.to_string();
                    let mut writer = writer_clone.lock().await;
                    if let Err(e) = writer.write_all(data.as_bytes()).await {
                        println!("Failed to write to client: {}", e);
                        break;
                    }
                }
                Err(_) => break,
            }
        }
    });

    // Wait for either task to finish
    tokio::select! {
        _ = read_handle => {},
        _ = write_handle => {},
    }

    println!("Client disconnected");
    Ok(())
}

async fn execute_command(
    cmd: Command,
    state: &Arc<AppState>,
    tx: broadcast::Sender<Message>,
) -> Message {
    match cmd {
        Command::SetServer { address } => handle_set_server(state, &address).await,
        Command::Subscribe { channel } => handle_subscribe(state, &channel, tx).await,
        Command::Get { key } => handle_get(state, &key).await,
        Command::Set {
            key,
            value,
            expires_ms,
        } => handle_set(state, &key, &value, expires_ms).await,
        Command::Publish { channel, message } => handle_publish(state, &channel, &message).await,
    }
}

async fn handle_set_server(state: &Arc<AppState>, new_addr: &str) -> Message {
    *state.server_addr.write().await = new_addr.to_string();

    // Clear existing client to force reconnection
    *state.client.write().await = None;

    // Try to connect to the new server
    match state.connect().await {
        Ok(_) => Message::info(format!("Connected to server: {}", new_addr)),
        Err(e) => Message::error(format!("Failed to connect to {}: {}", new_addr, e)),
    }
}

async fn handle_subscribe(
    state: &Arc<AppState>,
    channel: &str,
    tx: broadcast::Sender<Message>,
) -> Message {
    if let Err(e) = state.ensure_connected().await {
        return Message::error(format!("Connection failed: {}", e));
    }

    let state_clone = state.clone();
    let channel_name = channel.to_string();
    let tx_redis = tx.clone();

    tokio::spawn(async move {
        if let Err(e) = subscribe_to_channel(&state_clone, &channel_name, tx_redis).await {
            eprintln!("Subscription error: {}", e);
        }
    });

    Message::info(format!("Subscribing to channel: {}", channel))
}

async fn handle_get(state: &Arc<AppState>, key: &str) -> Message {
    if let Err(e) = state.ensure_connected().await {
        return Message::error(format!("Connection failed: {}", e));
    }

    let mut client_guard = state.client.write().await;
    if let Some(client) = client_guard.as_mut() {
        match client.get(key).await {
            Ok(Some(value)) => {
                let value_str = String::from_utf8_lossy(&value).to_string();
                Message::get_result(key, Some(value_str))
            }
            Ok(None) => Message::get_result(key, None),
            Err(e) => Message::error(format!("GET failed: {}", e)),
        }
    } else {
        Message::error("No active connection".to_string())
    }
}

async fn handle_set(
    state: &Arc<AppState>,
    key: &str,
    value: &str,
    expires_ms: Option<u64>,
) -> Message {
    if let Err(e) = state.ensure_connected().await {
        return Message::error(format!("Connection failed: {}", e));
    }

    let mut client_guard = state.client.write().await;
    if let Some(client) = client_guard.as_mut() {
        let value_bytes = Bytes::from(value.to_string());
        let result = if let Some(ms) = expires_ms {
            client
                .set_expires(key, value_bytes, Duration::from_millis(ms))
                .await
        } else {
            client.set(key, value_bytes).await
        };

        match result {
            Ok(_) => Message::set_result(true),
            Err(e) => Message::error(format!("SET failed: {}", e)),
        }
    } else {
        Message::error("No active connection".to_string())
    }
}

async fn handle_publish(state: &Arc<AppState>, channel: &str, message: &str) -> Message {
    if let Err(e) = state.ensure_connected().await {
        return Message::error(format!("Connection failed: {}", e));
    }

    let mut client_guard = state.client.write().await;
    if let Some(client) = client_guard.as_mut() {
        let message_bytes = Bytes::from(message.to_string());
        match client.publish(channel, message_bytes).await {
            Ok(_) => Message::new(
                MessageType::PublishResult,
                format!("{}: {}", channel, message),
            ),
            Err(e) => Message::error(format!("PUBLISH failed: {}", e)),
        }
    } else {
        Message::error("No active connection".to_string())
    }
}

async fn subscribe_to_channel(
    state: &Arc<AppState>,
    channel_name: &str,
    tx: broadcast::Sender<Message>,
) -> Result<(), Box<dyn Error + Send + Sync>> {
    // Subscriptions need their own client connection
    let addr = state.server_addr.read().await.clone();
    let client = Client::connect(&addr).await?;

    let mut subscriber = client
        .subscribe(vec![channel_name.to_string().into()])
        .await?;

    println!("Subscribed to channel: {}", channel_name);

    // Notify UI that subscription is active
    let msg = Message::info(format!("Subscribed to channel: {}", channel_name));
    let _ = tx.send(msg);

    loop {
        if let Some(msg) = subscriber.next_message().await? {
            let content = String::from_utf8_lossy(&msg.content).to_string();
            let monitor_msg = Message::subscription(channel_name, &content);
            let _ = tx.send(monitor_msg);
        }
    }
}

async fn socket_server() -> Result<(), Box<dyn Error + Send + Sync>> {
    if Path::new(SOCKET_PATH).exists() {
        std::fs::remove_file(SOCKET_PATH)?;
    }

    let listener = UnixListener::bind(SOCKET_PATH)?;
    println!("MQ Backend listening on {}", SOCKET_PATH);

    let (tx, _) = broadcast::channel::<Message>(100);
    let state = Arc::new(AppState::new().await);

    // Try to connect to default server
    if let Err(e) = state.connect().await {
        eprintln!(
            "Warning: Could not connect to default server {}: {}",
            DEFAULT_SERVER, e
        );
    }

    loop {
        let (stream, _) = listener.accept().await?;
        let tx = tx.clone();
        let state = state.clone();

        tokio::spawn(async move {
            if let Err(e) = handle_client(stream, tx, state).await {
                eprintln!("Client error: {}", e);
            }
        });
    }
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn Error + Send + Sync>> {
    println!("Starting MQ Backend Service...");

    if let Err(e) = socket_server().await {
        eprintln!("Socket server error: {}", e);
    }

    Ok(())
}

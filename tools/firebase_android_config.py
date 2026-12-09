"""Read only Firebase Android public client configuration; never print its contents."""
import json

def load_android_config(root, env, app_id):
    raw = env.get('NSRSVP_GOOGLE_SERVICES_JSON', '').strip()
    source = 'Codemagic environment variable'
    if not raw:
        file = root / 'google-services.json'
        if not file.is_file():
            raise ValueError('Set NSRSVP_GOOGLE_SERVICES_JSON in nsrsvp_firebase_android or add google-services.json at the repository root and use an Android JSON file workflow.')
        raw = file.read_text(encoding='utf-8-sig')
        source = 'repository root google-services.json'
    try:
        cfg = json.loads(raw)
    except (ValueError, TypeError):
        raise ValueError('Expected the raw Android google-services.json content, not Base64 or a file path.') from None
    if not isinstance(cfg, dict) or 'private_key' in cfg or cfg.get('type') == 'service_account':
        raise ValueError('Use only the Android client JSON, never the server service account.')
    info = cfg.get('project_info')
    if not isinstance(info, dict) or not info.get('project_id') or not info.get('project_number'):
        raise ValueError('Missing Firebase Android project_info fields.')
    clients = cfg.get('client')
    if not isinstance(clients, list):
        raise ValueError('Missing Firebase Android client list.')
    for client in clients:
        if not isinstance(client, dict):
            continue
        ci=client.get('client_info')
        if not isinstance(ci,dict):
            continue
        android=ci.get('android_client_info')
        if isinstance(android,dict) and android.get('package_name')==app_id and ci.get('mobilesdk_app_id'):
            keys=client.get('api_key')
            if isinstance(keys,list) and any(isinstance(k,dict) and k.get('current_key') for k in keys):
                return cfg, source
    raise ValueError('Android client configuration missing or package mismatch: expected '+app_id)

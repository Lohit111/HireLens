"""Firebase configuration and initialization for HireLens."""

import os
import logging
from typing import Optional

import firebase_admin
from firebase_admin import credentials, messaging


logger = logging.getLogger(__name__)


# Global Firebase app instance
_firebase_app: Optional[firebase_admin.App] = None


def initialize_firebase() -> bool:
    """Initialize Firebase Admin SDK.
    
    Returns:
        bool: True if initialization successful, False otherwise.
    """
    global _firebase_app
    
    try:
        # Check if already initialized
        if _firebase_app is not None:
            return True
        
        # Try to get service account credentials from environment
        firebase_key_path = os.getenv("FIREBASE_SERVICE_ACCOUNT_KEY_PATH")
        
        if not firebase_key_path:
            logger.warning(
                "[FIREBASE] FIREBASE_SERVICE_ACCOUNT_KEY_PATH not set. "
                "Firebase notifications will not work. "
                "Please set this environment variable to your Firebase service account JSON file."
            )
            return False
        
        if not os.path.exists(firebase_key_path):
            logger.warning(
                f"[FIREBASE] Service account key file not found: {firebase_key_path}"
            )
            return False
        
        # Initialize Firebase with service account credentials
        creds = credentials.Certificate(firebase_key_path)
        _firebase_app = firebase_admin.initialize_app(creds)
        
        logger.info("[FIREBASE] Firebase Admin SDK initialized successfully")
        return True
        
    except Exception as e:
        logger.error(f"[FIREBASE] Failed to initialize Firebase: {e}")
        return False


def get_firebase_app() -> Optional[firebase_admin.App]:
    """Get the Firebase app instance.
    
    Returns:
        firebase_admin.App or None: The initialized app or None if not initialized.
    """
    return _firebase_app


def is_firebase_enabled() -> bool:
    """Check if Firebase is properly initialized and enabled.
    
    Returns:
        bool: True if Firebase is ready to use.
    """
    return _firebase_app is not None


async def send_fcm_notification(
    fcm_token: str,
    title: str,
    body: str,
    data: Optional[dict] = None,
) -> bool:
    """Send a notification via Firebase Cloud Messaging.
    
    Args:
        fcm_token: Device FCM token to send to.
        title: Notification title.
        body: Notification body/message.
        data: Optional dictionary of additional data to send with notification.
    
    Returns:
        bool: True if sent successfully, False otherwise.
    """
    if not is_firebase_enabled():
        logger.warning(
            f"[FIREBASE] Firebase not initialized. Cannot send notification to {fcm_token}"
        )
        return False
    
    try:
        message = messaging.Message(
            notification=messaging.Notification(
                title=title,
                body=body,
            ),
            data=data or {},
            token=fcm_token,
        )
        
        response = messaging.send(message)
        logger.info(
            f"[FCM] Notification sent successfully. Message ID: {response}"
        )
        return True
        
    except messaging.UnregisteredError:
        logger.warning(f"[FCM] FCM token is unregistered: {fcm_token}")
        return False
    except messaging.InvalidArgumentError as e:
        logger.error(f"[FCM] Invalid argument when sending notification: {e}")
        return False
    except Exception as e:
        logger.error(f"[FCM] Failed to send notification: {e}")
        return False

import os

from django.contrib.auth import get_user_model
from django.contrib.auth.models import Group
from django.core.management.base import BaseCommand
from django.db import transaction


class Command(BaseCommand):
    help = (
        "Create the initial admin user from environment variables, only if no "
        "admin exists yet. Idempotent and non-destructive: it never deletes, "
        "truncates or overwrites existing data."
    )

    def handle(self, *args, **options):
        User = get_user_model()

        email = os.environ.get("DJANGO_ADMIN_EMAIL")
        password = os.environ.get("DJANGO_ADMIN_PASSWORD")

        if not email or not password:
            self.stdout.write(self.style.WARNING(
                "DJANGO_ADMIN_EMAIL / DJANGO_ADMIN_PASSWORD not set; skipping admin seed."
            ))
            return

        if User.objects.filter(is_superuser=True).exists():
            self.stdout.write("A superuser already exists; leaving it untouched.")
            return

        if User.objects.filter(email=email).exists():
            self.stdout.write(f"User {email} already exists; leaving it untouched.")
            return

        username = os.environ.get("DJANGO_ADMIN_USERNAME", "admin")
        first_name = os.environ.get("DJANGO_ADMIN_FIRST_NAME", "Admin")
        last_name = os.environ.get("DJANGO_ADMIN_LAST_NAME", "Account")

        with transaction.atomic():
            user = User(
                username=username,
                email=email,
                first_name=first_name,
                last_name=last_name,
                full_name=f"{first_name} {last_name}".strip(),
                role="ADMINISTRATOR",
                is_superuser=True,
                is_staff=True,
                is_active=True,
                active=True,
            )
            user.set_password(password)
            user.save()

            group, _ = Group.objects.get_or_create(name="Admins")
            user.groups.add(group)

        self.stdout.write(self.style.SUCCESS(f"Created admin user {email}."))

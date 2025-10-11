module Api
  class NotificationChannelsController < ApplicationController
    before_action :set_channel, only: [:show, :update, :destroy, :toggle]

    # GET /api/notification_channels
    def index
      channels = NotificationChannel.order(created_at: :desc)
      
      render json: {
        channels: channels.map { |channel| channel_json(channel) }
      }
    end

    # GET /api/notification_channels/:id
    def show
      render json: { channel: channel_json(@channel) }
    end

    # POST /api/notification_channels
    def create
      channel = NotificationChannel.new(channel_params)

      if channel.save
        render json: { channel: channel_json(channel) }, status: :created
      else
        render json: { errors: channel.errors.full_messages }, status: :unprocessable_entity
      end
    end

    # PATCH/PUT /api/notification_channels/:id
    def update
      if @channel.update(channel_params)
        render json: { channel: channel_json(@channel) }
      else
        render json: { errors: @channel.errors.full_messages }, status: :unprocessable_entity
      end
    end

    # DELETE /api/notification_channels/:id
    def destroy
      @channel.destroy
      head :no_content
    end

    # POST /api/notification_channels/:id/toggle
    def toggle
      @channel.update(enabled: !@channel.enabled)
      render json: { channel: channel_json(@channel) }
    end

    private

    def set_channel
      @channel = NotificationChannel.find(params[:id])
    rescue ActiveRecord::RecordNotFound
      render json: { error: 'Notification channel not found' }, status: :not_found
    end

    def channel_params
      params.require(:notification_channel).permit(:channel_type, :name, :enabled, config: {})
    end

    def channel_json(channel)
      {
        id: channel.id,
        channel_type: channel.channel_type,
        name: channel.name,
        config: channel.config,
        enabled: channel.enabled,
        created_at: channel.created_at,
        updated_at: channel.updated_at
      }
    end
  end
end

